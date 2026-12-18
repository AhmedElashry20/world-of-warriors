extends TestCase
## Rifle rules: fire rate, magazine, reload, aim-down-sights, spread, recoil, damage, hit geometry.

const DT := 1.0 / 60.0


func _rifle() -> WeaponData:
	return load("res://data/weapons/rifle.tres")


func _in(buttons: int, seq: int = 1) -> NetInput:
	var f := NetInput.new()
	f.seq = seq
	f.buttons = buttons
	return f


## Holds the given buttons for `seconds`, returning the number of shots fired.
func _hold(w: WeaponSim, buttons: int, seconds: float, speed: float = 0.0) -> int:
	var shots := 0
	for i in int(round(seconds / DT)):
		shots += (w.step(_in(buttons, i), DT, speed, true, false, 4.6, 7)["shots"] as Array).size()
	return shots


func test_rifle_data_loads() -> void:
	var r := _rifle()
	check(r != null, "data/weapons/rifle.tres loads")
	check_near(r.fire_interval(), 0.08, "750 rpm is one shot per 80 ms")


func test_fire_rate_matches_rpm() -> void:
	var w := WeaponSim.new(_rifle())
	var shots := _hold(w, NetInput.FIRE, 1.0)
	check(shots >= 12 and shots <= 13, "about 12.5 shots in one second at 750 rpm (got %d)" % shots)
	check_eq(w.ammo, 30 - shots, "each shot uses a round")


func test_tapping_cannot_beat_the_fire_rate() -> void:
	# A modified client pressing and releasing the trigger every tick, or at any other rhythm,
	# still gets no more than the rifle's rounds per minute.
	for every in [1, 2, 3, 5]:
		var w := WeaponSim.new(_rifle())
		var shots := 0
		for i in 120:
			var held: bool = (i / int(every)) % 2 == 0
			shots += (w.step(_in(NetInput.FIRE if held else 0, i), DT, 0.0, true, false, 4.6, 7)["shots"] as Array).size()
		check(shots <= 26, "tapping every %d tick(s) fires at most 750 rpm (%d shots in 2 s)" % [every, shots])


func test_magazine_empties_then_reloads() -> void:
	var r := _rifle()
	var w := WeaponSim.new(r)
	var shots := _hold(w, NetInput.FIRE, 3.0)
	check_eq(shots, 30, "a full magazine and no more")
	check(w.is_reloading(), "holding the trigger on empty starts a reload")
	_hold(w, 0, r.reload_empty_time + 0.1)
	check_eq(w.ammo, 30, "magazine refilled")
	check_eq(w.reserve, r.reserve - 30, "reserve paid for it")


func test_cannot_fire_while_reloading_or_sprinting() -> void:
	var w := WeaponSim.new(_rifle())
	_hold(w, NetInput.FIRE, 0.2)
	w.step(_in(NetInput.RELOAD), DT, 0.0, true, false, 4.6, 1)
	check(w.is_reloading(), "R starts a reload with a partly used magazine")
	check_eq(_hold(w, NetInput.FIRE, 0.5), 0, "no shots during the reload")
	var s := WeaponSim.new(_rifle())
	var shots := 0
	for i in 30:
		shots += (s.step(_in(NetInput.FIRE), DT, 7.0, true, true, 4.6, 1)["shots"] as Array).size()
	check_eq(shots, 0, "no shots while sprinting")


func test_dry_fire_when_out_of_everything() -> void:
	var w := WeaponSim.new(_rifle())
	w.ammo = 0
	w.reserve = 0
	var r := w.step(_in(NetInput.FIRE), DT, 0.0, true, false, 4.6, 1)
	check(r["dry"] and (r["shots"] as Array).is_empty(), "click, no shot")


func test_ads_tightens_spread_and_takes_time() -> void:
	var r := _rifle()
	var w := WeaponSim.new(r)
	var hip := w.spread(0.0, true, false, 4.6)
	_hold(w, NetInput.AIM, r.ads_time * 0.5)
	check(w.ads > 0.3 and w.ads < 0.7, "half way after half the ADS time (%.2f)" % w.ads)
	_hold(w, NetInput.AIM, r.ads_time)
	check_near(w.ads, 1.0, "fully aimed")
	var aimed := w.spread(0.0, true, false, 4.6)
	check(aimed < hip * 0.2, "aiming down sights is far more accurate (%.2f vs %.2f deg)" % [aimed, hip])
	check(w.spread(4.6, true, false, 4.6) > aimed, "moving adds spread")
	check(w.spread(0.0, false, false, 4.6) > aimed, "jumping adds spread")
	var still := WeaponSim.new(r)
	check(still.spread(0.0, true, true, 4.6) < still.spread(0.0, true, false, 4.6), "crouching reduces spread")


func test_lying_prone_steadies_the_aim_more_than_a_crouch() -> void:
	# net_player (and weapon_sim.step for the same input) passes spread() a 0.7 skill factor when
	# prone: lying down holds the cone tighter than a standing crouch, which gets only the crouch
	# factor. PROJECT_NOTES.md s4: spread shrinks with crouch -- and prone is steadier still.
	var w := WeaponSim.new(_rifle())
	var crouched := w.spread(0.0, true, true, 4.6, 1.0)
	var prone := w.spread(0.0, true, true, 4.6, 0.7)
	check(prone < crouched, "prone holds the cone tighter than a crouch (%.3f vs %.3f deg)" % [prone, crouched])


func test_firing_blooms_the_cone_and_then_it_recovers() -> void:
	# PROJECT_NOTES.md s4: spread grows with firing. Each shot blooms the aim out by spread_per_shot (the
	# recovery runs at the start of the next step, so right after a shot the bloom is still there).
	# This rifle recovers faster than it blooms, so the bloom is a per-shot spike, not a build-up.
	var w := WeaponSim.new(_rifle())
	var rest := w.spread(0.0, true, false, 4.6)
	var r := w.step(_in(NetInput.FIRE, 0), DT, 0.0, true, false, 4.6, 7)
	check((r["shots"] as Array).size() == 1, "one shot went off")
	check(w.bloom > 0.0, "the shot bloomed the aim out (bloom %.2f)" % w.bloom)
	check(w.spread(0.0, true, false, 4.6) > rest, "so the cone is wider right after the shot")
	# Let go of the trigger and the bloom settles back over the next moment (spread_recovery/sec).
	_hold(w, 0, 0.6)
	check(w.bloom == 0.0, "holding fire lets the bloom settle")
	check_near(w.spread(0.0, true, false, 4.6), rest, "and the cone is back to its resting width")


func test_a_hurt_arm_or_a_winded_hand_widens_the_cone() -> void:
	# net_player sets weapon.aim_factor to BalanceConfig.wound_arm_aim for a wounded arm and
	# fight_stamina_aim when stamina runs low in a fight; both are > 1, opening the whole cone.
	var w := WeaponSim.new(_rifle())
	var steady := w.spread(0.0, true, false, 4.6)
	var shake: float = cfg().wound_arm_aim
	check(shake > 1.0, "a wounded arm's aim factor opens, not closes, the cone (%.2f)" % shake)
	w.aim_factor = shake
	check_near(w.spread(0.0, true, false, 4.6), steady * shake, "a shaky hand widens the cone by just that factor")


## The owner: "a shot in the arm, the aim is weak". A hurt arm also takes the kick harder.
func test_a_hurt_arm_kicks_harder() -> void:
	var a := WeaponSim.new(_rifle())
	var b := WeaponSim.new(_rifle())
	b.kick_factor = cfg().wound_arm_kick
	check(cfg().wound_arm_kick > 1.0 and cfg().wound_arm_aim >= 1.5, "a hurt arm: the kick stronger, the cone half as wide again")
	_hold(a, NetInput.FIRE, 0.05)
	_hold(b, NetInput.FIRE, 0.05)
	check(a.recoil.x > 0.0, "the first shot kicks up")
	check_near(b.recoil.x, a.recoil.x * cfg().wound_arm_kick, "the hurt arm's first kick, by just that factor")


func test_recoil_has_a_pattern() -> void:
	var rifle: WeaponData = load("res://data/weapons/rifle.tres")
	var pistol: WeaponData = load("res://data/weapons/pistol.tres")
	# The first shots go straight up; then the pattern swings aside and back.
	for b in range(1, WeaponSim.PATTERN_STRAIGHT + 1):
		check_eq(WeaponSim.pattern_side(rifle, b), 0.0, "shot %d goes straight up" % b)
	var seq: Array[float] = []
	for b in range(1, 30):
		seq.append(WeaponSim.pattern_side(rifle, b))
	var lo := seq.min() as float
	var hi := seq.max() as float
	check(maxf(absf(lo), absf(hi)) > 0.6, "then it swings aside (%.2f .. %.2f)" % [lo, hi])
	check(lo < -0.1 and hi > 0.1, "and back past the middle (a swing, not a drift)")
	# The same every burst, and its own for each weapon.
	check_eq(WeaponSim.pattern_side(rifle, 9), WeaponSim.pattern_side(rifle, 9), "the same pattern each burst")
	var differs := false
	for b in range(4, 20):
		differs = differs or absf(WeaponSim.pattern_side(rifle, b) - WeaponSim.pattern_side(pistol, b)) > 0.05
	check(differs, "each weapon has its own")
	# Two bursts of 12 from the same rifle end within the jitter of each other.
	var ends: Array[float] = []
	for run in 2:
		var w := WeaponSim.new(rifle)
		var input := NetInput.new()
		input.buttons = NetInput.FIRE
		for i in 90:
			input.seq = run * 1000 + i
			w.step(input, 1.0 / 60.0, 0.0, true, false, 4.0, run * 7919 + i)
		ends.append(w.recoil.y)
	check(absf(ends[0] - ends[1]) < rifle.recoil_side * 12.0 * WeaponSim.PATTERN_JITTER, "two bursts land close together (%.2f and %.2f deg)" % [ends[0], ends[1]])


func test_recoil_climbs_and_settles() -> void:
	var w := WeaponSim.new(_rifle())
	_hold(w, NetInput.FIRE, 0.5)
	check(w.recoil.x > 2.0, "sustained fire climbs (%.2f deg)" % w.recoil.x)
	check(w.recoil.x <= WeaponSim.MAX_RECOIL_UP, "climb is capped")
	_hold(w, 0, 1.0)
	check(w.recoil.length() < 0.1, "released trigger settles back (%.3f deg)" % w.recoil.length())
	# The settling follows recoil_recovery: none while the trigger is held (an empty gun's held
	# trigger too: it counts as firing), then e^(-rate x t) once it is let go.
	var r := WeaponSim.new(_rifle())
	_hold(r, NetInput.FIRE, 0.4)
	var peak := r.recoil.x
	r.ammo = 0
	r.reserve = 0
	_hold(r, NetInput.FIRE, 0.2)
	check_near(r.recoil.x, peak, "held on an empty magazine: the aim stays up", 1e-4)
	_hold(r, 0, 0.3)
	check_near(r.recoil.x, peak * exp(-r.data.recoil_recovery * 0.3), "let go: it settles as e^(-%.1f t)" % r.data.recoil_recovery, 0.02)


func test_first_shot_follows_the_crosshair_when_aimed() -> void:
	var r := _rifle()
	var w := WeaponSim.new(r)
	_hold(w, NetInput.AIM, r.ads_time + 0.05)
	var res := w.step(_in(NetInput.FIRE | NetInput.AIM), DT, 0.0, true, false, 4.6, 99)
	var shot: Vector2 = res["shots"][0]
	check(shot.length() <= deg_to_rad(r.spread_ads) + 1e-5, "first aimed shot lands inside the ADS cone")


func test_shots_are_deterministic() -> void:
	var a := WeaponSim.new(_rifle())
	var b := WeaponSim.new(_rifle())
	var sa := []
	var sb := []
	for i in 40:
		sa.append_array(a.step(_in(NetInput.FIRE, i), DT, 3.0, true, false, 4.6, 1234 + i)["shots"])
		sb.append_array(b.step(_in(NetInput.FIRE, i), DT, 3.0, true, false, 4.6, 1234 + i)["shots"])
	check(sa == sb and not sa.is_empty(), "same inputs and seeds give the same bullets")
	check(a.to_array() == b.to_array(), "same state afterwards")
	var c := WeaponSim.new(_rifle())
	c.from_array(a.to_array())
	check(c.to_array() == a.to_array(), "state round-trips for reconciliation")


func test_damage_falloff_and_headshots() -> void:
	var r := _rifle()
	check_near(r.damage_at(10.0, false), 25.0, "full damage close")
	check_near(r.damage_at(10.0, true), 50.0, "headshot x2")
	check_near(r.damage_at(200.0, false), 25.0 * 0.7, "far shots keep 70%")
	check(r.damage_at(50.0, false) < 25.0 and r.damage_at(50.0, false) > 17.5, "linear in between")
	var hp := 80 + 4 * 5
	check_eq(hp, 100, "range players have 100 HP (80 + 4 x Endurance 5)")
	check_eq(ceili(hp / r.damage_at(10.0, false)), 4, "four body shots kill up close")
	check_eq(ceili(hp / r.damage_at(10.0, true)), 2, "two headshots kill up close")


func test_hitboxes() -> void:
	var feet := Vector3(0, 0, -10)
	var o := Vector3(0, 1.62, 0)
	var head := Hitscan.hit_player(o, Vector3(0, 0, -1), feet, false, 100.0)
	check(not head.is_empty() and head["head"], "eye-level shot hits the head")
	check_near(head["dist"], 10.0 - Hitscan.HEAD_RADIUS, "at the right distance", 0.01)
	var body := Hitscan.hit_player(Vector3(0, 1.0, 0), Vector3(0, 0, -1), feet, false, 100.0)
	check(not body.is_empty() and not body["head"], "chest shot hits the body")
	check(Hitscan.hit_player(Vector3(0.6, 1.0, 0), Vector3(0, 0, -1), feet, false, 100.0).is_empty(), "shot past the side misses")
	check(Hitscan.hit_player(o, Vector3(0, 0, -1), feet, true, 100.0).is_empty(), "crouched target ducks under an eye-level shot")
	check(Hitscan.hit_player(o, Vector3(0, 0, -1), feet, false, 5.0).is_empty(), "out of range misses")
	# Crouched, the head is where the model draws it: lower and ahead of the feet (facing -Z here).
	var at_head := Hitscan.hit_pose(feet + Vector3(3, Hitscan.HEAD_CROUCH, -Hitscan.HEAD_CROUCH_AHEAD), Vector3(-1, 0, 0), feet, FpsMovement.CROUCH, 0.0, 0.0, 100.0)
	check(not at_head.is_empty() and at_head["head"], "crouched: a shot at the head drawn (1.0 m, ahead of the feet) is a head shot")
	var over := Hitscan.hit_pose(feet + Vector3(3, 1.25, 0), Vector3(-1, 0, 0), feet, FpsMovement.CROUCH, 0.0, 0.0, 100.0)
	check(over.is_empty(), "crouched: nothing at 1.25 m over the feet (the head was there before)")
	var turned := Hitscan.hit_pose(feet + Vector3(-Hitscan.HEAD_CROUCH_AHEAD, Hitscan.HEAD_CROUCH, 3), Vector3(0, 0, -1), feet, FpsMovement.CROUCH, PI * 0.5, 0.0, 100.0)
	check(not turned.is_empty() and turned["head"], "crouched and facing -X: the head is ahead that way")
	# Sliding: lying back, feet first; the head low and behind the player's place.
	var slide_head := Hitscan.hit_pose(feet + Vector3(3, Hitscan.SLIDE_HEAD.y, Hitscan.SLIDE_HEAD.z), Vector3(-1, 0, 0), feet, FpsMovement.SLIDE, 0.0, 0.0, 100.0)
	check(not slide_head.is_empty() and slide_head["head"], "sliding: a shot at the head drawn (low, behind) is a head shot")
	var slide_feet := Hitscan.hit_pose(feet + Vector3(3, 0.15, -0.6), Vector3(-1, 0, 0), feet, FpsMovement.SLIDE, 0.0, 0.0, 100.0)
	check(not slide_feet.is_empty() and not slide_feet["head"], "sliding: the legs ahead are hit as the body")
	check(Hitscan.hit_pose(feet + Vector3(3, Hitscan.HEAD_CROUCH, -Hitscan.HEAD_CROUCH_AHEAD), Vector3(-1, 0, 0), feet, FpsMovement.SLIDE, 0.0, 0.0, 100.0).is_empty(),
		"sliding: nothing where a crouched head would be")
	check(Hitscan.direction(0.0, 0.0).is_equal_approx(Vector3(0, 0, -1)), "yaw 0 looks along -Z")


func test_pose_history_interpolates() -> void:
	var h := PoseHistory.new()
	for t in 10:
		h.record(100 + t, Vector3(t, 0, 0), false, true)
	var s := h.sample(104.5)
	check((s[0] as Vector3).is_equal_approx(Vector3(4.5, 0, 0)), "half way between ticks")
	check((h.sample(50.0)[0] as Vector3).is_equal_approx(Vector3.ZERO), "clamped to the oldest")
	for t in 100:
		h.record(200 + t, Vector3.ZERO, false, true)
	check_eq(h.oldest_tick(), 300 - PoseHistory.MAX_TICKS, "keeps one second")


func _pistol() -> WeaponData:
	return load("res://data/weapons/pistol.tres")


## The pistol fires once per trigger press, however long it is held, and again after a release.
func test_pistol_is_semi_automatic() -> void:
	var w := WeaponSim.new(_pistol())
	check(not w.data.automatic and w.data.magazine == 15, "pistol data: semi-automatic, 15 rounds")
	check_eq(_hold(w, NetInput.FIRE, 1.0), 1, "holding the trigger fires one round")
	_hold(w, 0, 0.1)
	check_eq(_hold(w, NetInput.FIRE, 0.1), 1, "a new press fires again")
	var shots := 0
	for i in 20:
		shots += _hold(w, NetInput.FIRE, 0.05)
		_hold(w, 0, 0.1)
	check_eq(shots, 13, "fast presses empty the magazine (15) and no more")


## Switching takes the new weapon's equip time: no shot, aim or reload until it is ready; a
## reload is abandoned; each weapon keeps its own ammo.
func test_switching_weapons() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	var step := func(buttons: int, seconds: float) -> int:
		var shots := 0
		for i in int(round(seconds / DT)):
			shots += (l.step(_in(buttons, i), DT, 0.0, true, false, 4.6, 7)["shots"] as Array).size()
		return shots
	check(step.call(NetInput.FIRE, 0.5) >= 6, "the rifle fires at the start")
	var rifle_ammo := l.weapons[0].ammo
	step.call(NetInput.RELOAD, 0.1)
	check(l.weapons[0].is_reloading(), "rifle reload starts")
	var out := l.step(_in(NetInput.SECONDARY | NetInput.FIRE), DT, 0.0, true, false, 4.6, 7)
	check(out["switched"] and l.slot == 1 and l.is_equipping(), "the switch button puts the pistol in the hands")
	check(not l.weapons[0].is_reloading() and l.weapons[0].ammo == rifle_ammo, "the rifle's reload is abandoned, its ammo kept")
	check_eq(step.call(NetInput.SECONDARY | NetInput.FIRE | NetInput.AIM, _pistol().equip_time - 0.05), 0, "no shot while drawing")
	check(l.current().ads == 0.0, "no aiming while drawing")
	check_eq(step.call(NetInput.SECONDARY | NetInput.FIRE, 0.2), 0, "a trigger held through the draw does not fire the pistol")
	step.call(NetInput.SECONDARY, 0.05)
	check_eq(step.call(NetInput.SECONDARY | NetInput.FIRE, 0.1), 1, "the drawn pistol fires on a new press")
	check(l.weapons[1].ammo == 14 and l.weapons[0].ammo == rifle_ammo, "each weapon keeps its own ammo")
	step.call(0, _rifle().equip_time + 0.05)
	check(l.slot == 0 and not l.is_equipping(), "releasing the switch button goes back to the rifle")
	var copy := Loadout.new([_rifle(), _pistol()])
	copy.from_array(l.to_array())
	check(copy.slot == l.slot and copy.weapons[1].ammo == 14 and copy.weapons[0].ammo == rifle_ammo, "the loadout survives the trip to clients")


## Holding the grenade button cooks one; letting go throws it with that much fuse gone; the weapon
## waits; two grenades, then none until respawn.
func test_grenade_throws() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	var out := {}
	var cooked := -1.0
	var shots := 0
	for i in 60:
		out = l.step(_in(NetInput.GRENADE | NetInput.FIRE, i), DT, 0.0, true, false, 4.6, 7)
		shots += (out["shots"] as Array).size()
	check(l.cook > 0.9 and shots == 0, "holding the button cooks the grenade and the rifle does not fire (%.2f s)" % l.cook)
	out = l.step(_in(0, 61), DT, 0.0, true, false, 4.6, 7)
	cooked = out.get("throw", -1.0)
	check(cooked > 0.95 and cooked < 1.1 and l.grenades == 1, "letting go throws it, cooked %.2f s, one left" % cooked)
	check_eq((l.step(_in(NetInput.FIRE, 62), DT, 0.0, true, false, 4.6, 7)["shots"] as Array).size(), 0, "the arm is still coming back: no shot")
	for i in 30:
		l.step(_in(0, 63 + i), DT, 0.0, true, false, 4.6, 7)
	check((l.step(_in(NetInput.FIRE, 100), DT, 0.0, true, false, 4.6, 7)["shots"] as Array).size() == 1, "then the rifle fires again")
	# Held for the whole fuse: it goes off in the hand, and the next needs a new press.
	var gone := -1.0
	for i in int(GrenadeSim.FUSE / DT) + 5:
		var o := l.step(_in(NetInput.GRENADE, 200 + i), DT, 0.0, true, false, 4.6, 7)
		if o.has("throw"):
			gone = o["throw"]
	check(is_equal_approx(gone, GrenadeSim.FUSE) and l.grenades == 0, "held for the whole fuse it leaves with no fuse left (%.2f)" % gone)
	for i in 10:
		l.step(_in(0, 400 + i), DT, 0.0, true, false, 4.6, 7)
	var none := true
	for i in 30:
		none = none and not l.step(_in(NetInput.GRENADE if i < 20 else 0, 500 + i), DT, 0.0, true, false, 4.6, 7).has("throw")
	check(none, "no grenades left, nothing is thrown")
	l.refill()
	check_eq(l.grenades, Loadout.GRENADES, "respawn gives the grenades back")


## A grenade lobbed over flat ground arcs, bounces lower each time, rolls to a stop, and the
## blast hurts less with distance.
func test_grenade_flight_and_blast() -> void:
	var ground := func(from: Vector3, to: Vector3) -> Dictionary:
		if to.y >= 0.0:
			return {}
		var t := from.y / maxf(from.y - to.y, 0.0001)
		return {"position": from.lerp(to, t), "normal": Vector3.UP}
	var g := GrenadeSim.new(Vector3(0, 1.6, 0), GrenadeSim.throw_velocity(0.0, 0.3, Vector3.ZERO))
	var peak := 0.0
	var landed_at := 0.0
	var t := 0.0
	var exploded := false
	while not exploded and t < 10.0:
		exploded = g.step(DT, ground)
		t += DT
		peak = maxf(peak, g.position.y)
		if landed_at == 0.0 and g.position.y < 0.06:
			landed_at = -g.position.z
	check(exploded and absf(t - GrenadeSim.FUSE) < DT * 1.5, "it explodes when the fuse runs out (%.2f s)" % t)
	check(peak > 2.8 and peak < 4.5, "thrown a little upwards it lobs (peak %.2f m)" % peak)
	check(landed_at > 15.0 and landed_at < 30.0, "it first lands %.1f m away" % landed_at)
	check(g.resting and g.position.y > 0.0 and g.position.y < 0.1, "it comes to rest on the ground (y %.3f)" % g.position.y)
	check(-g.position.z > landed_at and -g.position.z < landed_at + 8.0, "it bounces and rolls on a little (to %.1f m)" % -g.position.z)
	check(GrenadeSim.damage_at(0.5) >= 100.0, "close to it is lethal (%.0f)" % GrenadeSim.damage_at(0.5))
	check(GrenadeSim.damage_at(4.0) > 10.0 and GrenadeSim.damage_at(4.0) < 60.0, "at 4 m it wounds (%.0f)" % GrenadeSim.damage_at(4.0))
	check(GrenadeSim.damage_at(7.5) == 0.0, "beyond 7 m nothing")


## The throw solver's angle lands the grenade where it was asked to (flat ground, standing).
func test_grenade_aim_lands_on_target() -> void:
	var ground := func(from: Vector3, to: Vector3) -> Dictionary:
		if to.y >= 0.0:
			return {}
		var t := from.y / maxf(from.y - to.y, 0.0001)
		return {"position": from.lerp(to, t), "normal": Vector3.UP}
	for dist in [8.0, 15.0, 24.0]:
		var from := Vector3(0, 1.55, 0)
		var aim := GrenadeSim.aim_to_land(from, Vector3(0, 0, -dist))
		var g := GrenadeSim.new(from, GrenadeSim.throw_velocity(0.0, aim.x, Vector3.ZERO))
		var t := 0.0
		while g.position.y > GrenadeSim.RADIUS + 0.01 and t < 5.0:
			g.step(DT, ground)
			t += DT
		check(absf(-g.position.z - dist) < 1.0 and absf(t - aim.y) < 0.1, "aimed at %.0f m it lands at %.1f m after %.2f s (said %.2f s)" % [dist, -g.position.z, t, aim.y])
	var lob := GrenadeSim.aim_to_land(Vector3(0, 1.55, 0), Vector3(0, 0, -16), 9.8, true)
	var top := 0.0
	for pt in GrenadeSim.flight_points(Vector3(0, 1.55, 0), 0.0, lob.x, lob.y, 20):
		top = maxf(top, pt.y)
	var end := GrenadeSim.flight_points(Vector3(0, 1.55, 0), 0.0, lob.x, lob.y, 20)[-1]
	check(top > 6.0 and absf(-end.z - 16.0) < 0.3 and absf(end.y) < 0.3, "the high arc lobs over cover (top %.1f m) and comes down on target (%.1f m)" % [top, -end.z])
	check(GrenadeSim.aim_to_land(Vector3.ZERO, Vector3(0, 0, -80)) == Vector3.ZERO, "out of reach: no aim")


## The marksman rifle: semi-automatic, scoped, two body shots or one to the head kill (at range).
func test_marksman_rifle() -> void:
	var d: WeaponData = load("res://data/weapons/dmr.tres")
	check(not d.automatic and d.scope and d.magazine == 10, "dmr data: semi-automatic, scoped, 10 rounds")
	check(d.damage_at(80.0, false) * 2.0 >= 100.0 and d.damage_at(140.0, true) >= 100.0, "two body shots at 80 m or one head shot at 140 m kill")
	check(d.sound_kind() == "dmr" and is_equal_approx(d.sound_pitch, 1.0), "it has its own recording (a 7.62 carbine), at its own pitch")


## Choosing a primary: taken at the next refill (respawn), never the pistol; the chosen weapon is
## what travels to clients with the pistol.
func test_choosing_the_primary() -> void:
	var dmr: WeaponData = load("res://data/weapons/dmr.tres")
	var l := Loadout.new([_rifle(), _pistol(), dmr])
	l.choose_primary(1)
	check(l.next_primary == -1, "the pistol cannot be the primary")
	l.choose_primary(2)
	check(l.primary == 0 and l.current().data.id == "rifle", "the rifle stays until the next life")
	l.refill()
	check(l.primary == 2 and l.current().data.id == "dmr" and l.held_index() == 2, "after a respawn the marksman rifle is in the hands")
	l.step(_in(NetInput.SECONDARY), DT, 0.0, true, false, 4.6, 7)
	check(l.held_index() == 1 and l.current().data.id == "pistol", "the pistol is still slot 2")
	var copy := Loadout.new([_rifle(), _pistol(), dmr])
	copy.from_array(l.to_array())
	check(copy.primary == 2 and copy.slot == 1 and l.to_array().size() == Loadout.FIXED + 2, "clients get the primary and only the two carried weapons (and the throwables, and no second long gun)")


func _shotgun() -> WeaponData:
	return load("res://data/weapons/shotgun.tres")


## The shotgun: one press fires 8 pellets in a cone, a pump between shots; shells load one at a
## time, and a shot stops the loading.
func test_shotgun() -> void:
	var w := WeaponSim.new(_shotgun())
	var out := w.step(_in(NetInput.FIRE | NetInput.AIM, 1), DT, 0.0, true, false, 4.6, 7)
	var shots: Array = out["shots"]
	check(out["fired"] == 1 and shots.size() == 8 and out["pellets"] == 8, "one press, eight pellets (%d)" % shots.size())
	var widest := 0.0
	for a: Vector2 in shots:
		widest = maxf(widest, rad_to_deg(a.length()))
	check(widest > 1.0 and widest < 3.2 + 1.5, "pellets spread round the aim, up to %.1f degrees" % widest)
	check_eq(_hold(w, NetInput.FIRE, 0.5), 0, "holding the trigger does not fire again")
	check_eq(_hold(w, 0, 0.3) + _hold(w, NetInput.FIRE, 0.05), 8, "a new press after the pump fires again")
	check(_shotgun().damage_at(5.0, false) * 8 >= 100.0 and _shotgun().damage_at(30.0, false) * 8 < 40.0, "deadly up close, weak far off")
	# Reload a shell at a time; the trigger stops it.
	check_eq(w.ammo, 4, "two shots fired, four in the tube")
	_hold(w, NetInput.RELOAD, DT)
	_hold(w, 0, 0.85 + 0.5 + 0.05)
	check_eq(w.ammo, 6, "a shell per half second after the first (6)")
	w.ammo = 2
	w.reload_left = 0.0
	_hold(w, NetInput.RELOAD, DT)
	_hold(w, 0, 0.9)
	var loaded := w.ammo
	check(w.is_reloading() and loaded == 3, "loading shells: %d in, still loading" % loaded)
	var fired := (w.step(_in(NetInput.FIRE, 900), DT, 0.0, true, false, 4.6, 7)["fired"] as int)
	check(fired == 1 and not w.is_reloading(), "pulling the trigger stops the loading and fires")


## Picking long guns up off the ground (PUBG's two primaries): the first goes into the free second
## slot (nothing dropped); with both full, it takes the place of the one in the hands, which is
## handed back to be dropped; with the pistol in the hands, of the first; a respawn returns the kit.
func test_picking_up_a_weapon() -> void:
	var dmr: WeaponData = load("res://data/weapons/dmr.tres")
	var shotgun: WeaponData = load("res://data/weapons/shotgun.tres")
	var l := Loadout.new([_rifle(), _pistol(), dmr, shotgun])
	l.weapons[0].ammo = 12
	var dropped := l.take(3, 4, 9)
	check(dropped[0] == -1, "a free second slot: nothing dropped (%s)" % [dropped])
	check(l.primary == 0 and l.primary2 == 3 and l.slot == 2 and l.held_index() == 3 and l.current().ammo == 4 and l.current().reserve == 9,
		"the shotgun is in the hands as the second long gun, 4 + 9 shells, the rifle kept")
	check(l.is_equipping(), "it has to be brought up first")
	dropped = l.take(2, 10, 20)
	check(dropped == [3, 4, 9] and l.primary2 == 2 and l.primary == 0, "both full, the shotgun in the hands: it is swapped for the marksman rifle (%s)" % [dropped])
	l.slot = 1
	dropped = l.take(3, 2, 2)
	check(dropped == [0, 12, 120] and l.primary == 3 and l.slot == 0, "with the pistol in the hands: the first long gun is swapped (%s)" % [dropped])
	l.refill()
	check(l.primary == 0 and l.primary2 == -1 and l.current().data.id == "rifle", "after a respawn the chosen kit is back, no second gun")


## The three weapons are chosen by level (SECONDARY the pistol, WEAPON2 the second long gun), and
## the state goes to clients and back with the second gun's ammo.
func test_two_long_guns() -> void:
	var shotgun: WeaponData = load("res://data/weapons/shotgun.tres")
	var l := Loadout.new([_rifle(), _pistol(), load("res://data/weapons/dmr.tres"), shotgun])
	var f := NetInput.new()
	f.buttons = NetInput.WEAPON2
	for i in 5:
		l.step(f, 1.0 / 60.0, 0.0, true, false, 5.0, i)
	check_eq(l.slot, 0, "no second gun: asking for it keeps the first")
	l.take(3, 6, 18)
	f.buttons = 0
	for i in 5:
		l.step(f, 1.0 / 60.0, 0.0, true, false, 5.0, i)
	check(l.slot == 2, "picked up: it stays in the hands while the player's request (unchanged) catches up")
	f.buttons = NetInput.WEAPON2
	l.slot = 0
	l.asked_last = 0
	for i in 5:
		l.step(f, 1.0 / 60.0, 0.0, true, false, 5.0, i)
	check(l.slot == 2 and l.held_index() == 3, "WEAPON2: the second long gun in the hands")
	f.buttons = NetInput.SECONDARY | NetInput.WEAPON2
	l.step(f, 1.0 / 60.0, 0.0, true, false, 5.0, 9)
	check_eq(l.held_index(), 1, "SECONDARY wins: the pistol")
	var copy := Loadout.new([_rifle(), _pistol(), load("res://data/weapons/dmr.tres"), shotgun])
	copy.from_array(l.to_array())
	check(copy.primary2 == 3 and copy.weapons[3].ammo == 6 and copy.weapons[3].reserve == 18 and copy.slot == 1, "a client gets the second gun and its shells")
	l.weapons[3].ammo = 0
	l.weapons[3].reserve = 0
	f.buttons = NetInput.WEAPON2
	for i in 60:
		l.step(f, 1.0 / 60.0, 0.0, true, false, 5.0, i)
	check_eq(l.slot, 0, "an emptied second gun: the first long gun instead")


## A combat operation starts with the pistol only: an emptied long gun stays put away (asking for
## it gives the pistol), and picking a gun up brings it back to the hands.
func test_empty_long_gun_stays_away() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	l.strip_primary()
	var f := NetInput.new()
	for i in 60:
		l.step(f, 1.0 / 60.0, 0.0, true, false, 5.0, i)
	check_eq(l.slot, 1, "asking for the long gun while it is empty: the pistol stays in the hands")
	l.take(0, 30, 60)
	for i in 120:
		l.step(f, 1.0 / 60.0, 0.0, true, false, 5.0, i)
	check(l.slot == 0 and not l.primary_empty(), "a picked-up gun comes to the hands")


## A smoke grenade (PUBG's): with SMOKE held the throw is a smoke, from its own count; with none
## left none is pulled; a respawn gives it back; clients get the count and the choice.
func test_smoke_grenade() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	var out := {}
	for i in 20:
		out = l.step(_in(NetInput.GRENADE | NetInput.SMOKE, i), DT, 0.0, true, false, 4.6, 7)
	out = l.step(_in(NetInput.SMOKE, 21), DT, 0.0, true, false, 4.6, 7)
	check(out.has("throw") and out.get("throw_smoke", false) and l.smokes == 0 and l.grenades == Loadout.GRENADES, "with smoke chosen the throw is a smoke (%d smokes, %d grenades left)" % [l.smokes, l.grenades])
	for i in 30:
		l.step(_in(0, 22 + i), DT, 0.0, true, false, 4.6, 7)
	l.step(_in(NetInput.GRENADE | NetInput.SMOKE, 60), DT, 0.0, true, false, 4.6, 7)
	check_eq(l.cook, 0.0, "no smoke left: none is pulled")
	l.step(_in(0, 61), DT, 0.0, true, false, 4.6, 7)
	for i in 10:
		out = l.step(_in(NetInput.GRENADE, 62 + i), DT, 0.0, true, false, 4.6, 7)
	out = l.step(_in(0, 80), DT, 0.0, true, false, 4.6, 7)
	check(out.has("throw") and not out.get("throw_smoke", true) and l.grenades == Loadout.GRENADES - 1, "a frag still comes from the grenades")
	var copy := Loadout.new([_rifle(), _pistol()])
	copy.from_array(l.to_array())
	check_eq(copy.smokes, 0, "clients get the smoke count")
	l.refill()
	check_eq(l.smokes, Loadout.SMOKES, "respawn gives the smoke back")


## Healing (PUBG's): a bandage gives 15 over 4 s up to 75; a kit brings the player to 75 over 6 s;
## the weapon cannot fire meanwhile; sprinting stops it with the item kept; not above 75; clients
## get the counts and the time left.
func test_healing() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	var healed := [0.0]
	l.on_heal = func(to: float) -> void: healed[0] = to
	check(l.bandages == Loadout.START_BANDAGES and l.kits == 0, "a respawn gives two bandages")
	var f := NetInput.new()
	f.buttons = NetInput.HEAL
	l.hp_now = 40.0
	l.step(f, 0.1, 0.0, true, false, 5.0, 1)
	check(l.heal_kind == "bandage" and l.is_busy(), "HEAL hurt, no kit: a bandage is put on; the weapon waits")
	var fire := NetInput.new()
	fire.buttons = NetInput.FIRE
	l.step(fire, 0.1, 0.0, true, false, 5.0, 2)
	check(l.heal_left == 0.0 and l.bandages == Loadout.START_BANDAGES, "a shot stops the bandage, the bandage kept (the owner, Dec 17)")
	l.step(f, 0.1, 0.0, true, false, 5.0, 2)
	var swap := NetInput.new()
	swap.buttons = NetInput.SECONDARY
	l.step(swap, 0.1, 0.0, true, false, 5.0, 2)
	check(l.heal_left == 0.0 and l.bandages == Loadout.START_BANDAGES, "a weapon change stops it too")
	l.step(NetInput.new(), 0.1, 0.0, true, false, 5.0, 2)
	l.step(f, 0.1, 0.0, true, false, 5.0, 2)
	check(l.heal_kind == "bandage", "HEAL again: on again")
	for i in 40:
		l.step(NetInput.new(), 0.1, 0.0, true, false, 5.0, 3 + i)
	check(is_equal_approx(healed[0], 55.0) and l.bandages == Loadout.START_BANDAGES - 1, "4 s later: 40 -> 55, one bandage used")
	l.kits = 1
	l.hp_now = 30.0
	l.step(f, 0.1, 0.0, true, false, 5.0, 50)
	check(l.heal_kind == "kit", "badly hurt with a kit: the kit")
	l.step(NetInput.new(), 0.1, 0.0, true, true, 5.0, 51)
	check(l.heal_left == 0.0 and l.kits == 1, "sprinting stops it, the kit kept")
	l.step(f, 0.1, 0.0, true, false, 5.0, 52)
	for i in 70:
		l.step(NetInput.new(), 0.1, 0.0, true, false, 5.0, 60 + i)
	check(is_equal_approx(healed[0], Loadout.HEAL_CAP) and l.kits == 0, "the kit: up to 75")
	l.hp_now = 80.0
	l.step(f, 0.1, 0.0, true, false, 5.0, 200)
	check(l.heal_left == 0.0, "above 75: nothing to heal")
	l.hp_now = 50.0
	l.step(f, 0.1, 0.0, true, false, 5.0, 201)
	var copy := Loadout.new([_rifle(), _pistol()])
	copy.from_array(l.to_array())
	check(copy.bandages == l.bandages and copy.kits == 0 and copy.heal_kind == "bandage" and copy.heal_left > 0.0, "a client gets the counts and the healing under way")


## The syringe (the owner: "the cure when the blood is low is a syringe"): HEAL takes it first,
## over SYRINGE_TIME, up to full health (above a kit's 75); none carried: as before.
func test_syringe() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	var healed := [0.0]
	l.on_heal = func(to: float) -> void: healed[0] = to
	l.syringes = 1
	l.kits = 1
	l.hp_now = 30.0
	var f := NetInput.new()
	f.buttons = NetInput.HEAL
	l.step(f, 0.1, 0.0, true, false, 5.0, 1)
	check(l.heal_kind == "syringe" and is_equal_approx(l.heal_left, Loadout.SYRINGE_TIME - 0.0), "HEAL with a syringe and a kit: the syringe")
	for i in int(Loadout.SYRINGE_TIME * 10.0) + 1:
		l.step(NetInput.new(), 0.1, 0.0, true, false, 5.0, 2 + i)
	check(is_equal_approx(healed[0], Loadout.SYRINGE_TO) and l.syringes == 0 and l.kits == 1, "5 s later: 30 -> 100, the syringe used, the kit kept")
	l.hp_now = 90.0
	l.step(f, 0.1, 0.0, true, false, 5.0, 100)
	check(l.heal_left == 0.0, "at 90 with no syringe left: nothing (bandages and kits stop at 75)")
	l.syringes = 1
	l.step(f, 0.1, 0.0, true, false, 5.0, 101)
	check(l.heal_kind == "syringe", "at 90 with a syringe: the syringe (it goes to 100)")


## Pills (the owner: "boosters he takes any time, that raise his energy"): BOOST at full health
## too, PILL_BOOST energy each, up to BOOST_MAX; the energy runs down, gives a little health back
## and above BOOST_FAST a faster run; clients get it.
func test_pills_and_energy() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	l.pills = 3
	l.hp_now = 100.0
	var f := NetInput.new()
	f.buttons = NetInput.BOOST
	l.step(f, 0.1, 0.0, true, false, 5.0, 1)
	check(l.heal_kind == "pills", "BOOST at full health: the pills are taken")
	for i in int(Loadout.PILL_TIME * 10.0) + 1:
		l.step(NetInput.new(), 0.1, 0.0, true, false, 5.0, 2 + i)
	check(is_equal_approx(l.boost, Loadout.PILL_BOOST) and l.pills == 2, "2 s later: energy 40, two pills left")
	check(is_equal_approx(l.boost_speed(), 1.0), "40: no faster run yet")
	l.boost = 90.0
	check(is_equal_approx(l.boost_speed(), Loadout.BOOST_SPEED), "above 60: the faster run")
	var back := 0.0
	for i in 100:
		back += l.step_boost(0.1)
	check(absf(back - Loadout.BOOST_REGEN * 10.0) < 1e-6 and absf(l.boost - (90.0 - Loadout.BOOST_DRAIN * 10.0)) < 1e-6, "10 s: 5 health back, the energy down by 3")
	l.boost = 0.05
	check(l.step_boost(1.0) <= Loadout.BOOST_REGEN * 1.0 and l.boost == 0.0, "running out: no more than it had")
	check(is_equal_approx(l.step_boost(1.0), 0.0), "none: nothing")
	l.boost = 70.0
	var copy := Loadout.new([_rifle(), _pistol()])
	copy.from_array(l.to_array())
	check(copy.pills == 2 and is_equal_approx(copy.boost, 70.0), "a client gets the pills and the energy")
	l.boost = Loadout.BOOST_MAX
	l.step(f, 0.1, 0.0, true, false, 5.0, 200)
	check(l.heal_left == 0.0, "full of energy: none taken")


## The backpack's three levels (the owner: "from the weakest to the strongest"): each carries more.
func test_backpack_levels() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	check_eq(l.max_of("bandages"), Loadout.MAX_BANDAGES, "no backpack: the counts as before")
	var was := l.max_of("bandages")
	for lv in [1, 2, 3]:
		l.pack = lv
		check(l.max_of("bandages") > was and l.max_of("pills") > Loadout.MAX_PILLS, "level %d carries more (%d bandages)" % [lv, l.max_of("bandages")])
		was = l.max_of("bandages")
	var copy := Loadout.new([_rifle(), _pistol()])
	copy.from_array(l.to_array())
	check_eq(copy.pack, 3, "a client gets the backpack's level")
	l.refill()
	check_eq(l.pack, 0, "a respawn: none")


## The backpack: a long gun leaves with its rounds and the hands go to what is left; meds leave a
## roll (up to three) or one kit; nothing leaves while healing.
func test_dropping_from_the_backpack() -> void:
	var shotgun: WeaponData = load("res://data/weapons/shotgun.tres")
	var l := Loadout.new([_rifle(), _pistol(), load("res://data/weapons/dmr.tres"), shotgun])
	l.take(3, 6, 18)
	check(l.slot == 2 and l.primary2 == 3, "set-up: the shotgun in the hands as the second gun")
	var got := l.drop("gun2")
	check(got == [3, 6, 18] and l.primary2 == -1 and l.slot == 0 and l.equip_left > 0.0, "the second gun leaves with its rounds; the first comes into the hands, drawn (%s)" % str(got))
	check(l.drop("gun2").is_empty(), "no second gun: nothing to leave")
	var rifle_rounds := [l.weapons[0].ammo, l.weapons[0].reserve]
	got = l.drop("gun1")
	check(got == [0, rifle_rounds[0], rifle_rounds[1]] and l.primary_empty() and l.slot == 1, "the first gun leaves with its rounds; the pistol comes out (%s)" % str(got))
	check(l.drop("gun1").is_empty(), "an empty first slot: nothing to leave")
	l.bandages = 5
	l.kits = 1
	check(l.drop("bandage") == ["bandage", 3] and l.bandages == 2, "a roll of three bandages")
	check(l.drop("bandage") == ["bandage", 2] and l.bandages == 0, "then the last two")
	check(l.drop("bandage").is_empty(), "none left")
	l.heal_left = 2.0
	check(l.drop("kit").is_empty() and l.kits == 1, "not while putting one on")
	l.heal_left = 0.0
	check(l.drop("kit") == ["kit", 1] and l.kits == 0, "a kit")
	check(l.drop("pistol").is_empty(), "the pistol is kept")


const RangeScript := preload("res://scenes/range/range.gd")


## A stun grenade: with FLASH held the throw is one, from its own count (not the smokes' or the
## frags'); clients get the count; a respawn gives it back. Blinding: nearer and facing it is
## worse, out of range nothing, looking away a little; the white holds then fades.
func test_stun_grenade() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	var out := {}
	for i in 20:
		out = l.step(_in(NetInput.GRENADE | NetInput.FLASH, i), DT, 0.0, true, false, 4.6, 7)
	out = l.step(_in(NetInput.FLASH, 21), DT, 0.0, true, false, 4.6, 7)
	check(out.has("throw") and out.get("throw_flash", false) and not out.get("throw_smoke", true) and l.flashes == 0
		and l.smokes == Loadout.SMOKES and l.grenades == Loadout.GRENADES, "with the stun grenade chosen the throw is one, from its own count")
	check_eq(RangeScript.throw_kind(out), RangeScript.GRENADE_FLASH, "the server reads it as a stun grenade")
	for i in 30:
		l.step(_in(0, 22 + i), DT, 0.0, true, false, 4.6, 7)
	l.step(_in(NetInput.GRENADE | NetInput.FLASH, 60), DT, 0.0, true, false, 4.6, 7)
	check_eq(l.cook, 0.0, "none left: none is pulled")
	var copy := Loadout.new([_rifle(), _pistol()])
	copy.from_array(l.to_array())
	check(copy.flashes == 0 and copy.smokes == Loadout.SMOKES, "clients get the count")
	l.refill()
	check_eq(l.flashes, Loadout.FLASHES, "respawn gives it back")
	var eye := Vector3(0, 1.6, 0)
	var near_facing: float = RangeScript.flash_strength_at(eye, Vector3.FORWARD, Vector3(0, 1.0, -3))
	var far_facing: float = RangeScript.flash_strength_at(eye, Vector3.FORWARD, Vector3(0, 1.0, -15))
	var near_away: float = RangeScript.flash_strength_at(eye, Vector3.BACK, Vector3(0, 1.0, -3))
	check(near_facing > 0.75 and far_facing < near_facing * 0.5 and near_away > 0.1 and near_away < near_facing * 0.4,
		"close and facing %.2f, far %.2f, close looking away %.2f" % [near_facing, far_facing, near_away])
	check_eq(RangeScript.flash_strength_at(eye, Vector3.FORWARD, Vector3(0, 1.0, -25)), 0.0, "out of range: nothing")
	check(is_equal_approx(RangeHud.flash_white(0.9, 1.0, 4.0), 0.9) and RangeHud.flash_white(0.9, 3.0, 4.0) < 0.5 and RangeHud.flash_white(0.9, 4.0, 4.0) == 0.0, "white held, then fading, then gone")


## A smoke lobbed high is still up when its fuse runs out: it goes off on touching the ground, not
## in the air (a frag thrown the same way goes off up there).
func test_smoke_goes_off_on_the_ground() -> void:
	var ground := func(from: Vector3, to: Vector3) -> Dictionary:
		if to.y >= 0.0:
			return {}
		var t := from.y / maxf(from.y - to.y, 0.0001)
		return {"position": from.lerp(to, t), "normal": Vector3.UP}
	for smoke in [false, true]:
		var g := GrenadeSim.new(Vector3(0, 1.55, 0), GrenadeSim.throw_velocity(0.0, 1.38, Vector3.ZERO))
		g.waits_to_land = smoke
		var t := 0.0
		var off := false
		while not off and t < 20.0:
			off = g.step(DT, ground)
			t += DT
		if smoke:
			check(off and g.position.y < 0.2 and t > GrenadeSim.FUSE, "the smoke goes off on the ground (%.2f m up, at %.2f s)" % [g.position.y, t])
		else:
			check(off and g.position.y > 2.0 and absf(t - GrenadeSim.FUSE) < DT * 1.5, "a frag goes off where the fuse ends, up in the air (%.1f m)" % g.position.y)


## Legs (PUBG's and Call of Duty's limb damage): a shot at the knees is on the legs and does three
## quarters; at the chest it is not; crouched the line is lower; lying down there are none.
func test_leg_hits() -> void:
	var feet := Vector3(0, 0, -10)
	var at := func(h: float, stance: int) -> Dictionary:
		return Hitscan.hit_pose(Vector3(0, h, 0), Vector3(0, 0, -1), feet, stance, 0.0, 0.0, 50.0)
	var knee: Dictionary = at.call(0.5, FpsMovement.STAND)
	var chest: Dictionary = at.call(1.2, FpsMovement.STAND)
	check(not knee.is_empty() and knee["legs"] and not knee["head"], "standing, a shot at 0.5 m is on the legs")
	check(not chest.is_empty() and not chest["legs"], "at 1.2 m it is on the body")
	check(not at.call(0.6, FpsMovement.CROUCH).is_empty() and not at.call(0.6, FpsMovement.CROUCH)["legs"], "crouched, 0.6 m is the body already")
	check(at.call(0.3, FpsMovement.CROUCH)["legs"], "and 0.3 m the legs")
	var prone: Dictionary = Hitscan.hit_pose(Vector3(0, 0.2, 0), Vector3(0, 0, -1), Vector3(0, 0, -10), FpsMovement.PRONE, PI * 0.5, 0.0, 50.0)
	check(prone.is_empty() or not prone.get("legs", false), "lying down: no legs counted")
	var r: WeaponData = load("res://data/weapons/rifle.tres")
	check_near(r.damage_at(10.0, false, true), r.damage_at(10.0, false) * r.leg_multiplier, "a leg hit does the leg share")
	check(r.leg_multiplier < 1.0 and r.leg_multiplier >= 0.6, "less than a body hit (%.2f)" % r.leg_multiplier)
	check_near(r.damage_at(10.0, true, true), r.damage_at(10.0, true), "a headshot is a headshot")


## A hurt leg takes a first-aid kit, even at full health (the kit mends it: Wow::Loadout's
## bLimbHurt); none carried: nothing.
func test_kit_for_a_hurt_leg() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	l.hp_now = 100.0
	l.limb_hurt = true
	check_eq(l.heal_choice(), "", "no kit: nothing to mend it with")
	l.kits = 1
	check_eq(l.heal_choice(), "kit", "a kit, at full health")
	l.limb_hurt = false
	check_eq(l.heal_choice(), "", "the leg mended, full health: nothing")


## A bleeding is bound even at full health: a bandage, else a kit (Wow::Loadout's bBleeding).
func test_bandage_for_a_bleeding() -> void:
	var l := Loadout.new([_rifle(), _pistol()])
	l.hp_now = 90.0
	l.bleeding = true
	check_eq(l.heal_choice(), "bandage", "bleeding above 75: a bandage")
	l.bandages = 0
	check_eq(l.heal_choice(), "", "none carried, no kit: nothing")
	l.kits = 1
	check_eq(l.heal_choice(), "kit", "a kit instead")
	l.bleeding = false
	check_eq(l.heal_choice(), "", "not bleeding, above 75: nothing")


## A hurt arm (Wow::Wounds's arm): a hit at the side of a standing body is on the arm, one in the
## chest is not; the arm's wound widens every weapon's cone by its factor.
func test_arm_hits_and_shaky_aim() -> void:
	var feet := Vector3.ZERO
	# Facing -Z (yaw 0): the chest is ahead (-Z), the arms at the sides (+-X).
	check(not Hitscan.on_arm(Vector3(0.0, 1.0, -0.25), feet, false, 0.0, 0.0), "the chest: not the arm")
	check(Hitscan.on_arm(Vector3(0.25, 1.0, -0.05), feet, false, 0.0, 0.0), "the side: the arm")
	check(Hitscan.on_arm(Vector3(-0.25, 1.0, 0.05), feet, false, 0.0, 0.0), "the other side too")
	var front := Hitscan.hit_pose(Vector3(0, 1.0, -10.0), Vector3(0, 0, 1), feet, FpsMovement.STAND, 0.0, 0.0, 50.0)
	check(not front.is_empty() and not front["head"] and not front["legs"] and not front["arm"], "shot from the front at the chest: the torso")
	var side := Hitscan.hit_pose(Vector3(10.0, 1.0, 0.0), Vector3(-1, 0, 0), feet, FpsMovement.STAND, 0.0, 0.0, 50.0)
	check(not side.is_empty() and side["arm"], "shot from the side at chest height: the arm")
	var l := Loadout.new([_rifle(), _pistol()])
	var calm := l.current().spread(0.0, true, false, 5.0)
	l.aim_factor = 1.3
	l.step(NetInput.new(), 0.016, 0.0, true, false, 5.0, 1)
	check(absf(l.current().spread(0.0, true, false, 5.0) - calm * 1.3) < 1e-6, "a hurt arm: the cone 1.3 times as wide")
	l.limb_hurt = true
	l.kits = 1
	l.hp_now = 100.0
	check_eq(l.heal_choice(), "kit", "a kit mends it, at full health")


## A shotgun's pellets keep to a pattern: one near the aim, the rest round a ring with no big gap,
## turned and nudged from shot to shot, the same on every machine for the same seed.
func test_pellet_pattern() -> void:
	var spread := deg_to_rad(3.2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var a := WeaponSim.pellet_pattern(8, spread, rng)
	rng.seed = 77
	var b := WeaponSim.pellet_pattern(8, spread, rng)
	check_eq(a, b, "the same seed, the same pattern")
	check_eq(a.size(), 8, "eight pellets")
	var worst_gap := 0.0
	var ok := true
	for seed in 200:
		rng.seed = seed
		var p := WeaponSim.pellet_pattern(8, spread, rng)
		ok = ok and p[0].length() <= WeaponSim.PELLET_CENTRE * spread + 1e-6
		var angles: Array[float] = []
		for k in range(1, 8):
			var r: float = p[k].length() / spread
			ok = ok and r >= WeaponSim.PELLET_RING.x - 1e-4 and r <= WeaponSim.PELLET_RING.y + 1e-4
			angles.append(fposmod(p[k].angle(), TAU))
		angles.sort()
		for i in angles.size():
			var next: float = angles[(i + 1) % angles.size()] + (TAU if i == angles.size() - 1 else 0.0)
			worst_gap = maxf(worst_gap, next - angles[i])
	check(ok, "one pellet by the aim, the rest on the ring")
	check(worst_gap < TAU / 7.0 * 1.65, "no hole in the ring wider than %.0f degrees (%.0f)" % [rad_to_deg(TAU / 7.0 * 1.65), rad_to_deg(worst_gap)])
	rng.seed = 78
	var c := WeaponSim.pellet_pattern(8, spread, rng)
	check(c[1].distance_to(a[1]) > 1e-4, "another shot, the ring turned another way")


func test_a_ray_far_from_a_body_is_turned_away_without_changing_a_hit() -> void:
	# The quick test may only skip rays that miss: over many rays aimed round bodies in every
	# stance, turn and lean, the hits (and their parts) are the same with it as without.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1812
	var hits := 0
	var differ := 0
	var skipped := 0
	for i in 4000:
		var feet := Vector3(rng.randf_range(-5, 5), rng.randf_range(-1, 1), rng.randf_range(-5, 5))
		var stance := rng.randi_range(0, 3)
		var yaw := rng.randf_range(-PI, PI)
		var lean := rng.randf_range(-1.0, 1.0)
		var wide := 1.6 if i % 2 == 0 else 0.35
		var aim := feet + Vector3(rng.randf_range(-wide, wide), rng.randf_range(-0.6, 2.2) if i % 2 == 0 else rng.randf_range(0.1, 1.7), rng.randf_range(-wide, wide))
		var o := aim + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)).normalized() * rng.randf_range(2.0, 60.0)
		var d := (aim - o).normalized()
		var max_d := maxf(o.distance_to(aim) + rng.randf_range(-3.0, 20.0), 0.5)
		var full := Hitscan.hit_pose_full(o, d, feet, stance, yaw, lean, max_d)
		var quick := Hitscan.hit_pose(o, d, feet, stance, yaw, lean, max_d)
		if not full.is_empty():
			hits += 1
		if not Hitscan.near_pose(o, d, feet, max_d):
			skipped += 1
		if full != quick:
			differ += 1
	check_eq(differ, 0, "every hit the same with the quick test (%d hits of 4000 rays)" % hits)
	check(hits > 800 and skipped > 200, "both hits and skipped rays were tried (%d hits, %d skipped)" % [hits, skipped])
	check(not Hitscan.near_pose(Vector3(0, 1.5, 0), Vector3(1, 0, 0), Vector3(0, 0, 30), 200.0), "a body 30 m beside the line is skipped")
	check(not Hitscan.near_pose(Vector3(0, 1.5, 0), Vector3(1, 0, 0), Vector3(40, 0, 0), 20.0), "a body past the reach is skipped")
	check(Hitscan.near_pose(Vector3(0, 1.5, 0), Vector3(1, 0, 0), Vector3(40, 0, 0.5), 100.0), "a body on the line is tried")
