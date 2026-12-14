class_name WeaponSim
extends RefCounted
## Deterministic state of one held firearm: ammo, fire timing, reload, aim-down-sights, spread and
## recoil. The server steps it with each input frame and decides every shot; the owning client
## steps an identical copy to predict shots without waiting. Random spread comes from a seed both
## sides know (peer id, input seq, shot number), so predicted tracers match the server's bullets.
##
## Recoil is an offset added to the player's look on both machines, so a modified client cannot
## remove it; the player fights it with the mouse as in any shooter.

const MAX_RECOIL_UP := 9.0
const MAX_RECOIL_SIDE := 4.0

var data: WeaponData
var ammo := 0
var reserve := 0
var cooldown := 0.0
var reload_left := 0.0
var ads := 0.0
var bloom := 0.0
## Degrees: x = up, y = side (positive turns left).
var recoil := Vector2.ZERO
var burst := 0
var sprint_out := 0.0
## Its attachments (Attachments bits).
var mods := 0
## The fire mode in use, an index into data.modes(); the switch held last tick (a press switches
## once); the rounds of a burst still to come.
var mode := 0
var mode_held := false
var burst_left := 0


func _init(weapon: WeaponData = null) -> void:
	data = weapon if weapon else WeaponData.new()
	refill()


## Rounds a full magazine holds (with an extended magazine, more).
func magazine() -> int:
	return Attachments.magazine(data.magazine, mods)


func refill() -> void:
	ammo = magazine()
	reserve = data.reserve
	cooldown = 0.0
	reload_left = 0.0
	ads = 0.0
	bloom = 0.0
	recoil = Vector2.ZERO
	burst = 0
	sprint_out = 0.0


## The fire mode in use: "auto", "burst" or "single".
func mode_name() -> String:
	var m := data.modes()
	return m[clampi(mode, 0, m.size() - 1)] if not m.is_empty() else "single"


func is_reloading() -> bool:
	return reload_left > 0.0


## The shooter's steadiness on the cone (a hurt arm: BalanceConfig.wound_arm_aim), set by the loadout.
var aim_factor := 1.0
## How hard the kick lands in the hands (a hurt arm: BalanceConfig.wound_arm_kick), set by the loadout.
var kick_factor := 1.0


## Current cone half-angle in degrees.
func spread(speed: float, grounded: bool, crouching: bool, run_speed: float, skill_factor: float = 1.0) -> float:
	var s := lerpf(data.spread_hip * Attachments.hip_spread(mods), data.spread_ads, ads)
	s += data.spread_move * clampf(speed / maxf(run_speed, 0.01), 0.0, 1.0) * (1.0 - ads * 0.7)
	if not grounded:
		s += data.spread_air
	s += bloom * (1.0 - ads * 0.6)
	if crouching:
		s *= data.spread_crouch_factor
	return s * skill_factor * aim_factor


## Advances one tick. Returns {"shots": [Vector2(yaw, pitch) radians, one per pellet], "fired":
## trigger shots, "pellets": per shot, "reload_started", "reload_done", "round_in" (a shell
## loaded), "dry"}. `sprinting` comes from the movement rules for the same input.
func step(input: NetInput, dt: float, speed: float, grounded: bool, sprinting: bool, run_speed: float, seed_base: int) -> Dictionary:
	var out := {"shots": [], "fired": 0, "pellets": data.pellets, "reload_started": false, "reload_done": false, "dry": false}
	# The fire-mode switch: once a press, to the weapon's next mode (not mid-burst).
	var switch := input.has(NetInput.FIRE_MODE)
	if switch and not mode_held and data.modes().size() > 1 and burst_left <= 0:
		mode = (mode + 1) % data.modes().size()
		out["mode"] = mode_name()
	mode_held = switch
	var m := mode_name()
	ads = move_toward(ads, 1.0 if input.has(NetInput.AIM) and not sprinting else 0.0, dt / maxf(data.ads_time * Attachments.aim_time(mods), 0.01))
	sprint_out = data.sprint_out_time if sprinting else maxf(sprint_out - dt, 0.0)
	# The trigger pulled out of a run: the gun comes up at once (a sixth of the wait), so the first
	# touch of the fire button shoots (it felt dead, the owner, Dec 13). The same for bots.
	if input.has(NetInput.FIRE) and not sprinting:
		sprint_out = minf(sprint_out, data.sprint_out_time / 6.0)
	bloom = move_toward(bloom, 0.0, data.spread_recovery * dt)

	if reload_left > 0.0 and data.reload_per_round and ammo > 0 and input.has(NetInput.FIRE) and cooldown <= 0.0:
		# A shell tube: pulling the trigger stops loading and fires what is in.
		reload_left = 0.0
	if reload_left > 0.0:
		reload_left -= dt
		if reload_left <= 0.0:
			reload_left = 0.0
			var take := mini(magazine() - ammo, reserve)
			if data.reload_per_round:
				take = mini(take, 1)
				out["round_in"] = true
			ammo += take
			reserve -= take
			if data.reload_per_round and ammo < magazine() and reserve > 0:
				reload_left = data.reload_time
			else:
				out["reload_done"] = true
	elif reserve > 0 and ammo < magazine() and (input.has(NetInput.RELOAD) or (ammo == 0 and input.has(NetInput.FIRE))):
		reload_left = data.reload_empty_time if ammo == 0 else data.reload_time
		burst = 0
		burst_left = 0
		out["reload_started"] = true

	var pressed := input.has(NetInput.FIRE)
	var ready := reload_left <= 0.0 and sprint_out <= 0.0 and not sprinting
	# A burst: a fresh press lets out burst_rounds, all of them even if the trigger is let go.
	if m == "burst" and pressed and burst == 0 and burst_left <= 0 and ready:
		burst_left = data.burst_rounds
	if not ready or m != "burst":
		burst_left = 0
	var trigger := (pressed or burst_left > 0) and ready
	# Single (and a burst's end): `burst` counts the shots of this trigger press (reset on release).
	var press_spent := (m == "single" and burst > 0) or (m == "burst" and burst_left <= 0 and burst > 0)
	cooldown -= dt
	if trigger and ammo <= 0 and cooldown <= 0.0:
		out["dry"] = true
		cooldown = data.fire_interval()
	while trigger and not press_spent and ammo > 0 and cooldown <= 0.0:
		# Prone steadies the aim a little more than crouching.
		var low := input.has(NetInput.CROUCH) or input.has(NetInput.PRONE)
		var cone := deg_to_rad(spread(speed, grounded, low, run_speed, 0.7 if input.has(NetInput.PRONE) else 1.0))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_base, burst])
		var ang := rng.randf() * TAU
		var r := sqrt(rng.randf()) * cone
		var aim := Vector2(input.yaw + deg_to_rad(recoil.y) + cos(ang) * r, input.pitch + deg_to_rad(recoil.x) + sin(ang) * r)
		# Pellets: in the weapon's pattern round the aim (the same on both machines: seeded).
		if data.pellets == 1:
			out["shots"].append(aim)
		else:
			for off: Vector2 in pellet_pattern(data.pellets, deg_to_rad(data.pellet_spread), rng):
				out["shots"].append(aim + off)
		out["fired"] += 1
		ammo -= 1
		burst += 1
		bloom = minf(bloom + data.spread_per_shot, data.spread_max_bloom)
		if m == "burst":
			burst_left -= 1
			cooldown += data.burst_interval() if burst_left > 0 else maxf(data.fire_interval(), data.burst_interval())
			press_spent = burst_left <= 0
		else:
			cooldown += data.fire_interval()
			press_spent = m == "single"
		var k := lerpf(1.0, data.recoil_ads_factor, ads) * kick_factor
		# Each weapon kicks in its own pattern, the same every burst (as Call of Duty's: a player
		# learns to pull against it), with a little randomness on top. It was mostly random.
		# (The pattern takes the place of recoil_side_bias's steady drift, which carried every long
		# burst to the side limit.)
		var side := pattern_side(data, burst) * data.recoil_side + rng.randf_range(-1.0, 1.0) * data.recoil_side * jitter_of(data)
		var up := data.recoil_up * (data.pattern_climb if burst > straight_of(data) else 1.0)
		recoil.x = minf(recoil.x + up * k * Attachments.kick_up(mods), MAX_RECOIL_UP)
		recoil.y = clampf(recoil.y + side * k * Attachments.kick_side(mods), -MAX_RECOIL_SIDE, MAX_RECOIL_SIDE)
	if not trigger or ammo <= 0:
		cooldown = maxf(cooldown, 0.0)
	if ammo <= 0:
		burst_left = 0
	if not pressed and burst_left <= 0:
		burst = 0
	# The aim only settles once the trigger is released, so a held burst keeps climbing.
	if not trigger:
		recoil = recoil.lerp(Vector2.ZERO, 1.0 - exp(-data.recoil_recovery * dt))
	return out


## Pellets keep to a pattern, as in PUBG and Call of Duty (a shotgun's spread was eight pellets
## each anywhere in the cone: some shots bunched them all to one side and missed a body square in
## front, others left a hole in the middle). One pellet goes near the aim, PELLET_CENTRE of the
## spread at most, and the rest spread evenly round a ring PELLET_RING of the spread out, each
## nudged a little (PELLET_NUDGE of its share of the ring, either way) and the ring turned any way
## round, so a shot is never the same picture twice but always reads as a ring with its middle.
const PELLET_CENTRE := 0.18
const PELLET_RING := Vector2(0.62, 1.0)
const PELLET_NUDGE := 0.3


## The offsets (yaw, pitch, radians) of `n` pellets from the aim, `spread` the cone's half angle,
## from `rng` (seeded by the shot, so the server and every client draw the same pattern).
static func pellet_pattern(n: int, spread: float, rng: RandomNumberGenerator) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var a0 := rng.randf() * TAU
	out.append(Vector2(cos(a0), sin(a0)) * rng.randf() * PELLET_CENTRE * spread)
	var ring := n - 1
	var turn := rng.randf() * TAU
	for k in ring:
		var a := turn + (float(k) + rng.randf_range(-PELLET_NUDGE, PELLET_NUDGE)) * TAU / float(ring)
		var r := rng.randf_range(PELLET_RING.x, PELLET_RING.y) * spread
		out.append(Vector2(cos(a), sin(a)) * r)
	return out


## How much of a shot's side kick is random, the rest the weapon's pattern.
const PATTERN_JITTER := 0.25
## Shots that go straight up before a pattern swings aside.
const PATTERN_STRAIGHT := 3


## The side kick (in units of recoil_side) of shot `burst` (1: the first) of a burst: none for the
## first PATTERN_STRAIGHT, then a swing to one side and back over about 18 shots. The side, and
## how wide and how fast the swing goes, come from the weapon's id, so each weapon has its own
## pattern, the same on the server and every client.
## Each of these can be set in the weapon's data (WeaponData.pattern_*); what is left unset comes
## from the id.
static func pattern_side(data: WeaponData, burst: int) -> float:
	var straight := straight_of(data)
	if burst <= straight:
		return 0.0
	var h := hash(data.id)
	var sign := 1.0 if h % 2 == 0 else -1.0
	if data.pattern_side != 0:
		sign = signf(float(data.pattern_side))
	var width := data.pattern_width if data.pattern_width > 0.0 else 0.7 + float((h / 2) % 50) / 100.0
	var pace := data.pattern_pace if data.pattern_pace > 0.0 else 0.3 + float((h / 100) % 20) / 100.0
	return sign * width * sin(float(burst - straight) * pace)


static func straight_of(data: WeaponData) -> int:
	return data.pattern_straight if data.pattern_straight >= 0 else PATTERN_STRAIGHT


static func jitter_of(data: WeaponData) -> float:
	return data.pattern_jitter if data.pattern_jitter >= 0.0 else PATTERN_JITTER


func to_array() -> Array:
	return [ammo, reserve, cooldown, reload_left, ads, bloom, recoil.x, recoil.y, burst, sprint_out, mods, mode, 1 if mode_held else 0, burst_left]


func from_array(a: Array) -> void:
	ammo = a[0]
	reserve = a[1]
	cooldown = a[2]
	reload_left = a[3]
	ads = a[4]
	bloom = a[5]
	recoil = Vector2(a[6], a[7])
	burst = a[8]
	sprint_out = a[9]
	mods = a[10] if a.size() > 10 else 0
	mode = a[11] if a.size() > 11 else 0
	mode_held = a.size() > 12 and a[12] != 0
	burst_left = a[13] if a.size() > 13 else 0
