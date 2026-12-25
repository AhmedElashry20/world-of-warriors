class_name BotBrain
extends RefCounted
## A server-side opponent. Each tick it decides one NetInput for its body, the way a player's
## keyboard and mouse would, so a bot moves, aims, shoots and reloads under exactly the rules
## (and through the same network code) as a player. States follow PROJECT_NOTES.md section 4:
## patrol -> investigate (a shot heard) -> combat -> search the last known position -> patrol.
## It knows about a player only by sight (a cone and a clear line), by sound (shots), or when
## the player comes very close. In a fight it looks for cover: a spot where crouching hides it
## from the player and standing lets it shoot, then hides and peeks in turn. A player who stays
## hidden behind cover gets a grenade lobbed at where they were last seen; a grenade landing near
## the bot sends it running.

enum State { PATROL, INVESTIGATE, COMBAT, SEARCH }

## Sight by day, standing, in clear air: the numbers are AiSenses' (the Unreal rules' own), which
## also shortens it at night, against a crouched or prone player and in rain (_perceive).
const SIGHT_RANGE := AiSenses.SIGHT_RANGE
## Half-angle of the view cone (radians, 65 degrees).
const SIGHT_CONE := AiSenses.SIGHT_CONE
## All-round awareness: footsteps and breathing this close.
const NOTICE_RANGE := AiSenses.NOTICE_RANGE
const HEARING := 45.0
## Seconds from first sight to the first shot.
const REACTION := 0.75
## How fast the bot can turn its view (radians per second).
const TURN_SPEED := 4.5
## Preferred distance band in a fight (metres).
const NEAR := 9.0
const FAR := 30.0
## Seconds without sight before the bot goes to search where it last saw the player.
const LOSE_AFTER := 3.0
## Share of the weapon's recoil the bot pulls back down (a player's mouse does the same).
const RECOIL_CONTROL := 0.7
## Perception runs every few ticks (rays are the expensive part).
const LOOK_EVERY := 4
## A player who has just come back is left alone this long (msec).
const SPAWN_GRACE := 2500
## Cover search: rings round the bot (metres) and directions per ring.
const COVER_RINGS := [2.5, 4.5, 7.0, 10.0]
const COVER_DIRECTIONS := 12
## Heights of a crouched head and a standing eye above the feet.
const HIDDEN_HEIGHT := 1.05
const PEEK_HEIGHT := 1.55
## Grenades: thrown at a player hidden for this long, within this distance band, at most this
## often (seconds, random within the range); and the distance a live grenade is fled from.
const GRENADE_HIDDEN := 1.0
## Call of Duty's flash and push: with the enemy hidden FLASH_NEAR-FLASH_FAR metres off, a bot with
## a stun grenade throws it there (always with no frag left, else FLASH_SHARE of the time), turns
## its back until it goes off (not to blind itself), then rushes where the enemy was for RUSH
## seconds, while they cannot see.
const FLASH_NEAR := 5.0
const FLASH_FAR := 18.0
const FLASH_SHARE := 0.4
const RUSH := 3.0
const GRENADE_NEAR := 8.0
const GRENADE_FAR := 32.0
const GRENADE_EVERY := Vector2(9.0, 16.0)
const GRENADE_FLEE := 7.5
## Healing (PUBG's bots): below HEAL_BELOW health, with a bandage or a kit, and no enemy in sight
## for HEAL_HIDDEN seconds (or not fighting), the bot crouches where it is and heals; an enemy
## coming into sight sends it back to the fight (moving off stops the healing, the item kept).
const HEAL_BELOW := 60.0
const HEAL_HIDDEN := 3.0
## Pills (the owner's boosters): out of sight, with pills and the energy below PILLS_BELOW, a bot
## hurt under PILLS_HURT health, or one in a fight or searching, takes them (the energy heals a
## little and quickens the run: Loadout.BOOST_*), crouched as for a bandage.
const PILLS_BELOW := 30.0
const PILLS_HURT := 85.0
## Hurt that badly in a fight with the enemy still about (seen within HEAL_HIDDEN, so no healing
## yet), a bot with a smoke lobs it between itself and where the enemy was (PUBG's bots do, to heal
## behind it): halfway, but at least SMOKE_MIN_THROW out and SMOKE_CLEAR short of the enemy; not
## with the enemy within SMOKE_NEAR (it fights instead) or beyond SMOKE_FAR; at most once in
## SMOKE_EVERY seconds. From standing still: on the move its own speed carries the smoke on.
## (A throw leaves at most 1.4 rad up, GrenadeSim.throw_velocity: the shortest lob is about 10.5 m;
## a short low throw rolls on for the whole fuse.)
const SMOKE_MIN_THROW := 10.5
const SMOKE_CLEAR := 6.0
const SMOKE_NEAR := 18.0
const SMOKE_FAR := 45.0
const SMOKE_EVERY := 20.0
## After the throw the bot goes SMOKE_BEHIND metres behind where its smoke goes off, on the line from
## the enemy, and waits there crouched until it can heal (it had sidestepped and walked on through
## the cloud in the fight, healing beside or past it); at most SMOKE_GO seconds in all (the cloud
## takes 2.5 s to spread, then 3 s out of sight).
const SMOKE_BEHIND := 4.0
const SMOKE_GO := 9.0

## Pushing to an objective under fire (hp zone, cp landmark, dom flag): a bot with an objective
## runs its route at a sprint, facing where it runs, instead of strafing at the enemy, unless the
## enemy is within PUSH_NEAR or it is hurt (below PUSH_HURT hp it fights from cover as before).
## A fight that stays that close for PUSH_FIGHT_MAX s is broken off: the bot pushes for PUSH_BREAK
## s anyway (nobody wins a stand-off in the open; the objective is worth more).
const PUSH_NEAR := 12.0
const PUSH_HURT := 40.0
const PUSH_FIGHT_MAX := 6.0
const PUSH_BREAK := 8.0
## Pushing with an enemy in sight within PUSH_FIRE m it fires on the walk, PUSH_BEAT s of it to
## PUSH_BEAT s of running (it used to run past them without a shot: a domination match in Riyadh
## saw 4 people fall in 200 s, the mode probe, 2026-12-25).
const PUSH_FIRE := 45.0
const PUSH_BEAT := 2.5
## Stuck on a route: JAM_AFTER s of walking it without getting JAM_MOVE m from where it was, and
## the way is made again (twice running: the bot also steps aside and tries a straight line).
const JAM_AFTER := 4.0
const JAM_MOVE := 1.5
## Progress that clears the count of re-plans.
const JAM_FREE := 6.0
## Seconds a bot that re-planned twice running jumps as it goes (wedged on a ledge or a prop).
const JAM_JUMP := 1.5
## A waypoint a stuck bot is within this many metres of counts as reached.
const JAM_SKIP := 3.0
## The clear line a stuck bot looks for to get out along, at least this long (m).
const ESCAPE_MIN := 3.0
## Kept within HELD_NEAR m of one place for HELD_AFTER s while walking a route, however much it
## shuffled about there: something the ways know nothing of stands across it (_way_round).
const HELD_NEAR := 6.0
const HELD_AFTER := 9.0
## A way's last point this far above or below the bot (m) is on another floor or a roof: not walked
## to straight, and once the bot stands within UNDER_THERE m of it flat, it is there (it looks up or
## down). The walk probe, Baghdad op, Dec 21: bots heard someone on a roof and walked into the wall
## under him for good, a quarter of all the time bots spent walking.
const CLIMB_STRAIGHT := 2.5
const UNDER_THERE := 8.0

var body: NetPlayer
var state := State.PATROL
var target: NetPlayer
var last_known := Vector3.ZERO
## Where live grenades are (set by the server each tick): the bot runs from those near it.
var dangers: PackedVector3Array = []
## The light and the air (set by the server each tick, from its time of day): at night a bot sees
## less far and less wide, in rain less far (AiSenses.sight_range_for and rain_sight).
var night := false
var sight_scale := 1.0
## How lit another is by night (Range.lit_share: a share of the sight range), where the lamps count.
var lit := Callable()
## The share of footsteps' range heard (set by the server each tick): rain covers them
## (AiSenses.rain_hearing).
var hear_scale := 1.0

var _rng := RandomNumberGenerator.new()
var _goal := Vector3.ZERO
var _route: Array = []
## Metres within which a bot goes straight to where it heard or last saw someone (see _set_state).
const STRAIGHT_WITHIN := 20.0
## On patrol, run (an objective to reach: Domination's flags, an operation's circle) instead of
## walking.
var hurry := false
## A place the bot must get to even while fighting (Hardpoint's zone; INF: none), and how near
## counts as there: further off, it fights on the move along its way there instead of taking cover.
var objective := Vector3.INF
var objective_radius := 6.0
var _route_fn := Callable()
var _wait := 0.0
var _seen_for := 0.0
var _unseen_for := 0.0
## Seconds no enemy has been in sight, hiding on purpose or not (for healing).
var _out_of_sight := 0.0
var _fire_left := 0.0
var _pause := 0.0
var _strafe := 0.0
var _strafe_left := 0.0
var _crouch := false
## The cover held is a corner (Call of Duty's and PUBG's lean): -1 or 1, the side to lean out to
## shoot (standing behind it hides the bot); 0: low cover, crouched behind it and standing up.
var _cover_lean := 0
## Leaning out now (-1 left, 1 right, 0 not).
var _lean_now := 0
var _aim_error := Vector2.ZERO
## The wander of the aim on top of _aim_error (sway_for), drifting to a new goal every SWAY_EVERY s.
var _sway := Vector2.ZERO
var _sway_goal := Vector2.ZERO
var _sway_left := 0.0
## The first shots' miss (a burst's start), gone in about a third of a second (KICK_SETTLE 1/s).
var _kick := Vector2.ZERO
const KICK_SETTLE := 7.0
const SWAY_EVERY := 0.25
## This contact's reaction time (reaction_for), and whether it is fought carelessly.
var _react := 0.75
var careless := false
## How good a shot (1: as before). Lower: the first aim further off, closing slower, and a slower
## reaction (a story's mercenaries, as console campaigns make their enemies easier than players).
var skill := 1.0


## A match bot's skill at a difficulty (Settings.bot_difficulty), from `roll` (0..1, one per bot):
## as PUBG Mobile's bots, most are weak and a few (the top share) better. Hard is as the bots were
## before the levels (1.0) and a little more.
const LEVEL_SKILL := {
	"easy": [0.8, Vector2(0.5, 0.65), Vector2(0.7, 0.9)],
	"normal": [0.7, Vector2(0.55, 0.75), Vector2(0.8, 0.95)],
	"hard": [0.6, Vector2(0.8, 0.95), Vector2(1.0, 1.15)],
}
## A bot's aim at another bot (never at a player: the owner's rule, a bot as strong as the player
## it fights, stays as LEVEL_SKILL has it): at least this. Easy bots on both sides of a team match
## missed each other 7 to 29 m apart for 20 s and more; 6 against 6 in Riyadh made 1 kill in 240 s
## (the playtest, Dec 19).
const DUEL_SKILL := 1.0
static func skill_for(difficulty: String, roll: float) -> float:
	var lv: Array = LEVEL_SKILL.get(difficulty, LEVEL_SKILL["easy"])
	var r := clampf(roll, 0.0, 1.0) if is_finite(roll) else 0.0
	var weak: float = lv[0]
	if r < weak:
		var w: Vector2 = lv[1]
		return lerpf(w.x, w.y, r / weak)
	var g: Vector2 = lv[2]
	return lerpf(g.x, g.y, (r - weak) / (1.0 - weak))


## Seconds from first seeing someone to the first shot (as PUBG Mobile's bots, about 0.4-0.8 s;
## a weaker bot a little slower, a better one quicker).
static func reaction_for(skill_now: float, roll: float) -> float:
	return lerpf(0.4, 0.8, clampf(roll, 0.0, 1.0)) * clampf(1.15 - 0.35 * skill_now, 0.7, 1.1)


## How far off (radians, one standard deviation) the aim keeps wandering while the bot holds a
## target: more the further it is, and when either of them is moving; less for a better shot.
static func sway_for(dist: float, target_speed: float, own_speed: float, skill_now: float) -> float:
	# (Over the skill squared: a strong bot is nearly as steady as before the levels, a weak one
	# wanders off the body past 30 m.)
	var k := maxf(skill_now, 0.1)
	return (0.002 + dist * 0.00008 + target_speed * 0.008 + own_speed * 0.012) / (k * k)


## The chance a bot fights a contact carelessly: no cover, reloading where it stands (a weak bot
## does, as PUBG Mobile's do; from skill 0.9 up none does).
static func careless_chance(skill_now: float) -> float:
	return clampf(0.9 - skill_now, 0.0, 0.6)
var _yaw := 0.0
var _pitch := 0.0
var _look_around := 0.0
var _stuck := 0.0
var _sidestep := 0.0
var _last_pos := Vector3.ZERO
var _tick := 0
var _visible := false
var _clear: Callable
## Cover in this fight (INF: none), when to look again, and the hide/peek cycle.
var _cover := Vector3.INF
var _cover_check := 0.0
var _peek := 0.0
var _hiding := false
## Grenade throw in progress: seconds of cooking left (-1: none), and the throw's look angles.
var _throw_cook := -1.0
var _throw_aim := Vector2.ZERO
var _grenade_wait := 0.0
var _smoke_wait := 0.0
## The throw under way is a smoke (SMOKE held with GRENADE).
var _throw_smoke := false
## The throw under way is a stun grenade (FLASH held with GRENADE); after it, seconds to look away
## (until it goes off) and then to rush.
var _throw_flash := false
var _look_away_left := 0.0
var _rush_left := 0.0
## How long this cover has been held, and what is left of a push out of it.
const HOLD_MOST := 11.0
const HOLD_BREAK := 5.0
var _held_for := 0.0
var _press_left := 0.0
## A place it does not leave (INF: none).
var post := Vector3.INF
var _pushing := false
var _push_clock := 0.0
var _close_fight := 0.0
var _break_left := 0.0
var _jam_at := Vector3.INF
var _jam_t := 0.0
var _jam_run := 0
var _held_at := Vector3.INF
var _held := 0.0
var _unjam_left := 0.0
## How many times a stuck bot has re-planned (for the tests and the logs).
var replans := 0
## Where to hide behind the smoke just thrown (INF: nowhere), and for how much longer.
var _hide_at := Vector3.INF
var _hide_left := 0.0


func _init(bot_body: NetPlayer, seed_value: int) -> void:
	body = bot_body
	_rng.seed = seed_value
	_yaw = _rng.randf() * TAU
	_grenade_wait = _rng.randf_range(2.0, GRENADE_EVERY.x)
	_falcon_wait = _rng.randf_range(FALCON_FIRST.x, FALCON_FIRST.y)


## Its falcon (FalconSim, docs/IDEAS.md 1): going to look where an enemy was heard or reported,
## at least FALCON_FROM metres off, it sends the falcon ahead over that place (the server says
## whether it may: its rest). Seconds before the first one, then after each the rest and a little.
const FALCON_FROM := 25.0
const FALCON_FIRST := Vector2(8.0, 40.0)
var _falcon_wait := 0.0


## A shot was fired at `from` by someone else: worth a look if it was close enough.
## Blinded by a stun grenade for `seconds`: sees nobody new, fires at nothing.
var _blind_left := 0.0
func blind(seconds: float) -> void:
	_blind_left = maxf(_blind_left, seconds)


## Metres within which a teammate's report of an enemy is acted on, and how often a bot reports
## the enemy it is fighting (msec).
const REPORT_RANGE := 60.0
const REPORT_EVERY := 2000
## When this bot last told its team where an enemy is (Time msec), for the server's reports.
var reported_at := -100000


## A teammate saw an enemy at `at` (the server passes it on, see Range._bot_reports): a bot not
## already fighting goes to see, as it would to a shot heard there (the owner: the bots should play
## as a team; each fought alone).
func hear_report(at: Vector3, reach := REPORT_RANGE) -> bool:
	if state == State.COMBAT or not body.alive or body.global_position.distance_to(at) > reach:
		return false
	last_known = at
	_set_state(State.INVESTIGATE)
	return true


## Team matches (Range._run_bots): sent towards where an enemy is now, its way made again from
## here even when already on the way to an older place (a place reported 10 s before was empty by
## the time it got there: the sides chased each other's old places 40 to 130 m apart, Dec 19).
const HUNT_KEEP_FROM := 45.0
const HUNT_KEEP := 30.0
func hunt(at: Vector3) -> void:
	if state == State.COMBAT or not body.alive:
		return
	last_known = at
	# On its way to near there already, and not close: the way kept. (Made again every few seconds
	# from where it stood, it started now at the street point ahead, now at the one behind, and the
	# bot went back and forth between the two.)
	if state == State.INVESTIGATE and _route.size() > 1 and body.global_position.distance_to(at) > HUNT_KEEP_FROM \
			and (_route[-1] as Vector3).distance_to(at) < HUNT_KEEP:
		return
	if state != State.PATROL:
		state = State.PATROL
	_set_state(State.INVESTIGATE)
	# Near but a wall between: round by the ways, not straight into the wall (sent straight, two
	# bots 4 m apart stood each side of a house wall for a minute, the probe, Dec 19).
	var eye := body.eye_position()
	if _route.size() == 1 and _route_fn.is_valid() and _clear.is_valid() \
			and not _clear.call(eye, Vector3(at.x, eye.y, at.z)):
		var way: Array = _route_fn.call(body.global_position, at)
		if not way.is_empty():
			_route = way


## Whether this bot has an enemy in sight it should tell the team about now (and notes it did).
func report_due() -> bool:
	var now := Time.get_ticks_msec()
	if state != State.COMBAT or not _visible or target == null or now - reported_at < REPORT_EVERY:
		return false
	reported_at = now
	return true


## Hit by `shooter` from `from`. Not fighting: as a shot heard. Fighting someone else: the one who
## hit it takes its attention when its target is out of sight or the shooter is nearer (it had kept
## on the one in front while another shot it from behind); the shooter is then in view out of the
## cone too (as a target is, near), so it turns and sees them.
func was_hit(from: Vector3, shooter: NetPlayer) -> void:
	if shooter == null or shooter == body:
		return
	if state != State.COMBAT:
		hear_shot(from, shooter)
		return
	if shooter == target:
		return
	var me := body.global_position
	if _visible and target and me.distance_to(target.global_position) <= me.distance_to(from):
		return
	target = shooter
	last_known = from
	_unseen_for = 0.0
	_seen_for = 0.0


func hear_shot(from: Vector3, shooter: NetPlayer) -> void:
	if state == State.COMBAT or shooter == body or body.global_position.distance_to(from) > HEARING:
		return
	last_known = from
	_set_state(State.INVESTIGATE)


## One input frame. `enemies`: the players (NetPlayer) it may fight. `clear(from, to)`: true when
## nothing solid is between the two points. `patrol`: places to walk between. `route(from, to)`:
## the waypoints to walk there (empty Callable: straight).
func think(dt: float, enemies: Array, clear: Callable, patrol: PackedVector3Array, route: Callable) -> NetInput:
	_tick += 1
	_clear = clear
	_route_fn = route
	var f := NetInput.new()
	if not body.alive:
		_set_state(State.PATROL)
		target = null
		_throw_cook = -1.0
		_throw_smoke = false
		_throw_flash = false
		_look_away_left = 0.0
		_rush_left = 0.0
		return f
	# Bots never run dry over a long fight.
	if body.weapon.reserve < body.weapon.data.magazine:
		body.weapon.reserve = body.weapon.data.reserve
	_blind_left = maxf(_blind_left - dt, 0.0)
	if _tick % LOOK_EVERY == 0:
		_perceive(enemies, clear)
	_grenade_wait -= dt
	_smoke_wait -= dt
	# A grenade close by: run from it, nothing else matters.
	var flee := _flee_from()
	if flee != Vector3.INF:
		_throw_cook = -1.0
		_throw_smoke = false
		_throw_flash = false
		_crouch = false
		f.move = _move_towards(flee, dt)
		_turn_towards(Vector3(flee.x, body.eye_position().y, flee.z), dt, true)
		f.yaw = _yaw
		f.pitch = _pitch
		f.buttons = NetInput.SPRINT if f.move.y < -0.5 else 0
		return f
	if _throw_cook >= 0.0 or _wants_smoke() or _wants_grenade():
		return _throw_step(dt, f)
	_out_of_sight = 0.0 if _visible else _out_of_sight + dt
	if (body.loadout.heal_left > 0.0 and not _visible) or _wants_heal() or _wants_pills():
		_hide_at = Vector3.INF
		return _heal_step(dt, f)
	# After a flash: back turned until it goes off, then the rush (fighting if the enemy shows).
	if _look_away_left > 0.0:
		_look_away_left -= dt
		var me := body.eye_position()
		_turn_towards(me + (me - last_known) * Vector3(1, 0, 1), dt, false)
		f.yaw = _yaw
		f.pitch = _pitch
		return f
	if _rush_left > 0.0:
		_rush_left -= dt
		if state != State.COMBAT or _visible:
			_rush_left = 0.0
		else:
			f.move = _move_towards(last_known, dt)
			_turn_towards(Vector3(last_known.x, body.eye_position().y, last_known.z), dt, true)
			f.yaw = _yaw
			f.pitch = _pitch
			f.buttons = NetInput.SPRINT
			return f
	if _hide_at != Vector3.INF:
		_hide_left -= dt
		if _hide_left <= 0.0 or body.hp >= HEAL_BELOW:
			_hide_at = Vector3.INF
		else:
			var flat := Vector2(_hide_at.x - body.global_position.x, _hide_at.z - body.global_position.z)
			_crouch = flat.length() < 0.8
			if not _crouch:
				f.move = _move_towards(_hide_at, dt)
			_turn_towards(Vector3(last_known.x, body.eye_position().y, last_known.z), dt, false)
			f.yaw = _yaw
			f.pitch = _pitch
			f.buttons = NetInput.CROUCH if _crouch else 0
			return f
	var move_to := Vector3.INF
	var look_at := Vector3.INF
	var buttons := 0
	var firing_on := false
	# (Up again once the fight or the bandage is over: a bot stayed crouched from then on, crawling
	# at 1.5 m/s to where it was sent, and a team match in Dubai went three minutes without a kill,
	# the mode probe, 2026-12-25.)
	if state != State.COMBAT:
		_crouch = false
		_held_for = 0.0
	match state:
		State.PATROL:
			if _wait > 0.0:
				_wait -= dt
				_look_around += dt
				look_at = body.eye_position() + Basis(Vector3.UP, _yaw + sin(_look_around * 0.8) * 0.9) * Vector3.FORWARD
			else:
				if _route.is_empty():
					_new_patrol_goal(patrol, route)
				move_to = _follow_route()
				if move_to == Vector3.INF:
					_wait = _rng.randf_range(2.0, 5.0)
					_look_around = 0.0
		State.INVESTIGATE, State.SEARCH:
			# An objective to get to comes before chasing a sound.
			move_to = _to_objective()
			if move_to == Vector3.INF:
				move_to = _follow_route()
			if move_to == Vector3.INF:
				# Arrived: look around for a while, then go back to patrolling.
				_wait += dt
				look_at = body.eye_position() + Basis(Vector3.UP, _yaw + _wait * 1.3) * Vector3.FORWARD
				if _wait > 5.0:
					_set_state(State.PATROL)
			else:
				buttons |= NetInput.SPRINT if state == State.INVESTIGATE else 0
		State.COMBAT:
			var fought := _fight(dt)
			move_to = _combat_step(dt)
			_push_clock += dt
			firing_on = _pushing and _visible and target != null and fmod(_push_clock, PUSH_BEAT * 2.0) < PUSH_BEAT \
					and body.global_position.distance_to(last_known) < PUSH_FIRE
			if _pushing and not firing_on:
				# On the run to the objective: no aiming or shooting on the way.
				fought &= ~(NetInput.AIM | NetInput.FIRE)
				buttons |= NetInput.SPRINT
			elif firing_on:
				fought &= ~NetInput.AIM
			buttons |= fought
	if state != State.COMBAT:
		_pushing = false
	if move_to != Vector3.INF:
		f.move = _move_towards(move_to, dt)
		if look_at == Vector3.INF and state != State.COMBAT:
			look_at = Vector3(move_to.x, body.eye_position().y, move_to.z)
	if state == State.COMBAT and target:
		look_at = _aim_point()
	if _pushing and not firing_on and move_to != Vector3.INF:
		look_at = Vector3(move_to.x, body.eye_position().y, move_to.z)
	if look_at != Vector3.INF:
		_turn_towards(look_at, dt, state == State.COMBAT)
	if state != State.PATROL or move_to == Vector3.INF:
		buttons &= ~NetInput.WALK
	elif state == State.PATROL and hurry:
		buttons |= NetInput.SPRINT
	elif state == State.PATROL:
		buttons |= NetInput.WALK
	if _crouch:
		buttons |= NetInput.CROUCH
	_unstick(dt, move_to != Vector3.INF and (state != State.COMBAT or _pushing))
	if _unjam_left > 0.0:
		_unjam_left -= dt
		buttons |= NetInput.JUMP
	if _lean_now != 0 and state == State.COMBAT:
		buttons |= NetInput.LEAN_RIGHT if _lean_now > 0 else NetInput.LEAN_LEFT
	# Sprinting needs forward movement and no aiming or crouching.
	if buttons & NetInput.SPRINT and (f.move.y > -0.5 or buttons & (NetInput.AIM | NetInput.CROUCH)):
		buttons &= ~NetInput.SPRINT
	# The recoil the weapon adds to the look, pulled back down like a player's mouse.
	var r := body.weapon.recoil
	f.yaw = wrapf(_yaw - deg_to_rad(r.y) * RECOIL_CONTROL, -PI, PI)
	f.pitch = clampf(_pitch - deg_to_rad(r.x) * RECOIL_CONTROL, -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)
	f.buttons = buttons
	# At a post (a marksman on a roof): it turns, aims and fires, and stays where it is.
	if post != Vector3.INF:
		f.move = Vector2.ZERO
		f.buttons &= ~(NetInput.SPRINT | NetInput.JUMP | NetInput.WALK)
	_falcon_wait -= dt
	if _wants_falcon():
		_falcon_wait = FalconSim.COOLDOWN + _rng.randf_range(5.0, 30.0)
		var d := (last_known - body.eye_position()).normalized()
		f.yaw = atan2(-d.x, -d.z)
		f.pitch = clampf(asin(d.y), -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)
		f.buttons |= NetInput.FALCON
	return f


func is_seeing() -> bool:
	return _visible or _out_of_sight < 1.5


func _wants_falcon() -> bool:
	return _falcon_wait <= 0.0 and (state == State.INVESTIGATE or state == State.SEARCH) \
		and not body.in_plane and not body.freefall and not body.chute and body.in_vehicle == 0 \
		and body.global_position.distance_to(last_known) > FALCON_FROM


# --- Perception ---------------------------------------------------------------

func _perceive(enemies: Array, clear: Callable) -> void:
	# (Blinded by a flash it sees no one, but still hears steps.)
	var blind := _blind_left > 0.0
	var eye := body.eye_position()
	var me := body.global_position
	var forward := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	var best: NetPlayer = null
	var best_d := INF
	var heard: NetPlayer = null
	for e: NetPlayer in enemies:
		# (A guest under someone's roof: neither seen nor heard, nor chased further.)
		if e.haven_left > 0.0:
			continue
		var stance := FpsMovement.PRONE if e.prone else (FpsMovement.CROUCH if e.crouching else FpsMovement.STAND)
		var chest := e.global_position + Vector3(0, e.eye_height() - 0.3, 0)
		var d := chest.distance_to(eye)
		# (Only one nearer than the nearest seen so far is looked at: the line of sight is the cost.)
		if not blind and d < best_d:
			# How far this one is seen: less at night, crouched or prone, and in rain (AiSenses, the
			# Unreal rules' sight). Someone just back is left alone; someone already being fought
			# stays in view a little longer, out of the cone too.
			var safe := e.spawned_at > 0 and Time.get_ticks_msec() - e.spawned_at < SPAWN_GRACE
			var reach := AiSenses.sight_range_for(e.alive, safe, stance, night, 5.0, sight_scale)
			if lit.is_valid() and reach > 0.0 and d < reach * AiSenses.LIT_SHARE:
				reach *= float(lit.call(e))
			if AiSenses.can_see(eye, forward, chest, reach, night, e == target, clear):
				best = e
				best_d = d
		# Footsteps near enough to hear, behind a wall too: a sprint from 15 m, a run or a walk from
		# 6, crouched or prone from 2, and in rain from nearer (AiSenses, the Unreal rules' hearing).
		if heard == null:
			var steps := AiSenses.steps_heard_within(e.alive, Vector2(e.velocity.x, e.velocity.z).length(), e.sprinting, stance)
			if AiSenses.hears_steps(me.distance_to(e.global_position), steps, hear_scale):
				heard = e
	_visible = best != null
	if best == null and heard and (state == State.PATROL or state == State.SEARCH):
		# Steps heard and no one in sight: it goes to see who is there.
		last_known = heard.global_position
		_set_state(State.INVESTIGATE)
	if best:
		if best != target or state != State.COMBAT:
			# A new contact: reaction time, and the first aim is off by more the further it is.
			_seen_for = 0.0
			var spread := (0.08 + best_d * 0.0025) / skill
			_aim_error = Vector2(_rng.randfn(0.0, spread), _rng.randfn(0.0, spread * 0.6))
			_react = reaction_for(skill, _rng.randf())
			careless = _rng.randf() < careless_chance(skill)
			_crouch = best_d > 20.0 and _rng.randf() < 0.4
		target = best
		last_known = best.global_position
		_unseen_for = 0.0
		_set_state(State.COMBAT)


# --- Grenades -----------------------------------------------------------------

## A point to run to, away from the nearest live grenade within GRENADE_FLEE (INF: none near).
func _flee_from() -> Vector3:
	var me := body.global_position
	var nearest := Vector3.INF
	for g in dangers:
		if g.distance_to(me) < GRENADE_FLEE and (nearest == Vector3.INF or g.distance_to(me) < nearest.distance_to(me)):
			nearest = g
	if nearest == Vector3.INF:
		return Vector3.INF
	var away := Vector3(me.x - nearest.x, 0.0, me.z - nearest.z)
	if away.length() < 0.1:
		away = Basis(Vector3.UP, _yaw) * Vector3.BACK
	return me + away.normalized() * 5.0


## Hurt in a fight that is still on, with a smoke and something to heal with: start throwing the
## smoke between itself and the enemy (sets the aim and a short cook; see SMOKE_AHEAD).
func _wants_smoke() -> bool:
	if state != State.COMBAT or _smoke_wait > 0.0 or _out_of_sight >= HEAL_HIDDEN:
		return false
	if body.hp >= HEAL_BELOW or body.loadout.smokes <= 0 or body.loadout.heal_choice() == "" or body.loadout.is_busy():
		return false
	var me := body.global_position
	var d := me.distance_to(last_known)
	if d < SMOKE_NEAR or d > SMOKE_FAR:
		return false
	var to := (last_known - me) * Vector3(1, 0, 1)
	var spot := me + to.normalized() * clampf(d * 0.5, SMOKE_MIN_THROW, d - SMOKE_CLEAR)
	var from := body.eye_position()
	var yaw := atan2(-to.x, -to.z)
	# Lobbed high: it comes down steeply and stays near where it lands. Thrown flat at the throw's
	# speed it hit the ground at 18 m/s and rolled on for its whole fuse, to the enemy's feet. The
	# low arc only under a roof.
	var aim := Vector3.ZERO
	for high in [true, false]:
		var a := GrenadeSim.aim_to_land(from, spot + Vector3(0, 0.1, 0), 9.8, high)
		if a != Vector3.ZERO and _arc_clear(from, yaw, a):
			aim = a
			break
	if aim == Vector3.ZERO:
		return false
	_smoke_wait = SMOKE_EVERY
	_throw_smoke = true
	var away := (spot - last_known) * Vector3(1, 0, 1)
	_hide_at = spot + away.normalized() * SMOKE_BEHIND
	_hide_left = SMOKE_GO
	_throw_aim = Vector2(yaw, aim.x)
	_throw_cook = 0.05
	return true


## Hurt (below HEAL_BELOW), bleeding or with a hurt limb, carrying something for it, and not under
## an enemy's eyes: a bleeding is bound and a limb mended even at high health (it would cost
## health, or the run and the aim, all fight long).
func _wants_heal() -> bool:
	var lo := body.loadout
	var wounded := lo.bleeding or lo.limb_hurt
	if (body.hp >= HEAL_BELOW and not wounded) or lo.heal_choice() == "" or lo.is_busy():
		return false
	return state != State.COMBAT or _out_of_sight >= HEAL_HIDDEN


## Pills (see PILLS_BELOW): out of sight as for healing.
func _wants_pills() -> bool:
	var lo := body.loadout
	if lo.pills <= 0 or lo.boost >= PILLS_BELOW or lo.is_busy() or _visible:
		return false
	if body.hp >= PILLS_HURT and state != State.COMBAT and state != State.SEARCH:
		return false
	return state != State.COMBAT or _out_of_sight >= HEAL_HIDDEN


## Healing (or pills): crouched and still, facing where the enemy was last seen, HEAL (BOOST) held.
func _heal_step(dt: float, f: NetInput) -> NetInput:
	_crouch = true
	if state == State.COMBAT or state == State.SEARCH:
		_turn_towards(Vector3(last_known.x, body.eye_position().y, last_known.z), dt, false)
	f.yaw = _yaw
	f.pitch = _pitch
	# (Once the hands are busy the button no longer matters: the item started is what is used.)
	var use := NetInput.HEAL if body.loadout.heal_left > 0.0 or _wants_heal() else NetInput.BOOST
	f.buttons = use | NetInput.CROUCH
	return f


## In a fight with the player out of sight for a while, at a throwing distance, with a grenade
## left and none thrown lately: start a throw at the last known place (sets the aim and the cook).
func _wants_grenade() -> bool:
	if state != State.COMBAT or _visible or _unseen_for < GRENADE_HIDDEN or _grenade_wait > 0.0:
		return false
	if body.loadout.is_busy():
		return false
	var d := body.global_position.distance_to(last_known)
	var lo := body.loadout
	var flash := lo.flashes > 0 and d >= FLASH_NEAR and d <= FLASH_FAR \
		and (lo.grenades <= 0 or d < GRENADE_NEAR or _rng.randf() < FLASH_SHARE)
	if not flash and (lo.grenades <= 0 or d < GRENADE_NEAR or d > GRENADE_FAR):
		return false
	_grenade_wait = _rng.randf_range(GRENADE_EVERY.x, GRENADE_EVERY.y)
	var from := body.eye_position()
	var to := last_known - from
	var yaw := atan2(-to.x, -to.z)
	# The low arc if its way is clear (it gets there sooner), else a lob over the cover.
	var aim := Vector3.ZERO
	for high in [false, true]:
		var a := GrenadeSim.aim_to_land(from, last_known + Vector3(0, 0.1, 0), 9.8, high)
		if a != Vector3.ZERO and _arc_clear(from, yaw, a):
			aim = a
			break
	if aim == Vector3.ZERO:
		return false
	# A little error, more with distance.
	_throw_aim = Vector2(yaw + _rng.randfn(0.0, 0.03), aim.x + _rng.randfn(0.0, 0.01 + d * 0.0006))
	# Cooked so that it goes off soon after landing (no time to throw it back or run).
	_throw_cook = clampf(GrenadeSim.FUSE - aim.y - 0.7, 0.05, 2.2)
	_throw_smoke = false
	_throw_flash = flash
	# (Looked away from the throw until it goes off: what is left of its fuse after the cooking,
	# and a little. Not its flight: a lob over cover flies longer than the fuse, and the bot
	# turned back 1.5 s after the flash.)
	_look_away_left = GrenadeSim.FUSE - _throw_cook + 0.2 if flash else 0.0
	return true


## True when nothing is in the way of a throw's flight until just before it lands.
func _arc_clear(from: Vector3, yaw: float, aim: Vector3) -> bool:
	var pts := GrenadeSim.flight_points(from, yaw, aim.x, aim.y * 0.92, 10)
	for i in pts.size() - 1:
		if not _clear.call(pts[i], pts[i + 1]):
			return false
	return true


## A throw in progress: stand, turn to the throw, hold the button while cooking, then let go.
func _throw_step(dt: float, f: NetInput) -> NetInput:
	_crouch = false
	var dy := wrapf(_throw_aim.x - _yaw, -PI, PI)
	var step := TURN_SPEED * dt
	_yaw = wrapf(_yaw + clampf(dy, -step, step), -PI, PI)
	_pitch += clampf(_throw_aim.y - _pitch, -step, step)
	f.yaw = _yaw
	f.pitch = _pitch
	var facing := absf(dy) < 0.05 and absf(_throw_aim.y - _pitch) < 0.03
	# (A smoke leaves the hand only once the bot has stopped: see SMOKE_MIN_THROW.)
	if _throw_smoke and Vector2(body.velocity.x, body.velocity.z).length() > 0.3:
		facing = false
	if facing or body.loadout.cook > 0.0:
		_throw_cook -= dt
		if _throw_cook > 0.0:
			f.buttons = NetInput.GRENADE | (NetInput.SMOKE if _throw_smoke else 0) | (NetInput.FLASH if _throw_flash else 0)
		else:
			# Released: the throw leaves this tick.
			_throw_cook = -1.0
			_throw_smoke = false
			if _throw_flash:
				_rush_left = RUSH
			_throw_flash = false
	return f


# --- Fighting -----------------------------------------------------------------

## Buttons for this tick of a fight: aim, fire in bursts, reload.
func _fight(dt: float) -> int:
	var buttons := 0
	# (Another bot as the target: at least DUEL_SKILL, see there.)
	var sk := skill if target == null or target.peer_id > 0 else maxf(skill, DUEL_SKILL)
	if _visible:
		_seen_for += dt
	elif not _hiding:
		# Out of sight while hiding on purpose does not count as losing the player.
		_unseen_for += dt
		if _unseen_for > LOSE_AFTER:
			_crouch = false
			_set_state(State.SEARCH)
			return 0
	# The first aim error closes while the bot keeps the target in view; some shake stays.
	_aim_error *= exp(-1.0 * dt * sk)
	var w := body.weapon
	var dist := body.global_position.distance_to(last_known)
	# The aim never settles dead on: it wanders, more far off and on the move.
	_sway_left -= dt
	if _sway_left <= 0.0:
		_sway_left = SWAY_EVERY
		var t_speed := Vector2(target.velocity.x, target.velocity.z).length() if target else 0.0
		var sd := sway_for(dist, t_speed, Vector2(body.velocity.x, body.velocity.z).length(), sk)
		_sway_goal = Vector2(_rng.randfn(0.0, sd), _rng.randfn(0.0, sd * 0.7))
	_sway = _sway.lerp(_sway_goal, 1.0 - exp(-6.0 * dt))
	_kick *= exp(-KICK_SETTLE * dt)
	if dist > 14.0:
		buttons |= NetInput.AIM
	if w.ammo == 0 or (w.ammo < 8 and (not _visible or _hiding)):
		return buttons | NetInput.RELOAD
	if not _visible or _seen_for < _react or w.is_reloading() or _hiding or _blind_left > 0.0:
		return buttons
	# Fire only roughly on target: bursts, then a pause for the recoil to settle.
	var on_target := absf(wrapf(_yaw - _desired_yaw(), -PI, PI)) < 0.08
	if _pause > 0.0:
		_pause -= dt
	elif on_target:
		if _fire_left <= 0.0:
			_fire_left = _rng.randf_range(0.18, 0.45) if dist > 25.0 else _rng.randf_range(0.3, 0.7)
			# The first shots of a burst go wide, and close in as it holds on.
			var kick := (0.003 + dist * 0.00006) / maxf(sk * sk, 0.01)
			_kick = Vector2(_rng.randfn(0.0, kick), _rng.randfn(0.0, kick * 0.6))
		_fire_left -= dt
		buttons |= NetInput.FIRE
		if _fire_left <= 0.0:
			_pause = _rng.randf_range(0.5, 1.1)
	return buttons


## Where to move in a fight: to cover if there is some, else hold a distance band, sidestep,
## and chase the last known place.
func _combat_step(dt: float) -> Vector3:
	var me := body.global_position
	var obj := _to_objective()
	_pushing = false
	if obj != Vector3.INF:
		_break_left = maxf(_break_left - dt, 0.0)
		var close := _visible and body.global_position.distance_to(last_known) < PUSH_NEAR
		_close_fight = _close_fight + dt if close else 0.0
		if _close_fight > PUSH_FIGHT_MAX:
			_close_fight = 0.0
			_break_left = PUSH_BREAK
		if body.hp >= PUSH_HURT and (_break_left > 0.0 or not close):
			_pushing = true
			_cover = Vector3.INF
			_hiding = false
			_crouch = false
			_lean_now = 0
			return obj
	else:
		_close_fight = 0.0
		_break_left = 0.0
	var to := last_known - me
	to.y = 0.0
	var d := to.length()
	_cover_check -= dt
	if _cover_check <= 0.0:
		_cover_check = 2.5
		# Keep the cover while it still hides us from where the player is; else look again.
		if careless:
			_cover = Vector3.INF
		elif _cover == Vector3.INF or not _covers(_cover):
			_cover = _find_cover() if d > NEAR else Vector3.INF
			_cover_lean = _cover_kind(_cover) if _cover != Vector3.INF and _cover_kind(_cover) != 2 else 0
	_lean_now = 0
	# Held the same cover for HOLD_MOST s: out of it and at them for a while (two bots each peeking
	# from their own corner stood 25 s and more at a time).
	_held_for = _held_for + dt if _cover != Vector3.INF else maxf(_held_for - dt * 2.0, 0.0)
	if _held_for > HOLD_MOST and body.hp >= PUSH_HURT:
		_held_for = 0.0
		_cover = Vector3.INF
		_cover_check = HOLD_BREAK
		_press_left = HOLD_BREAK
	if _press_left > 0.0:
		_press_left -= dt
		_hiding = false
		_crouch = false
		if not _visible or d > NEAR * 1.5:
			return last_known
	if _cover != Vector3.INF:
		var at := Vector2(_cover.x - me.x, _cover.z - me.z).length()
		if at > 0.7:
			_hiding = false
			_crouch = false
			return _cover
		# In cover: hide (crouched, reloading) and peek (standing, shooting) in turn; at a corner,
		# hide standing and peek leaning out.
		_peek -= dt
		if _peek <= 0.0:
			_hiding = not _hiding or body.weapon.ammo < 8
			_peek = _rng.randf_range(1.0, 2.0) if _hiding else _rng.randf_range(1.5, 3.0)
		_crouch = _hiding and _cover_lean == 0
		_lean_now = _cover_lean if not _hiding else 0
		return Vector3.INF
	_hiding = false
	if not _visible:
		return last_known
	_strafe_left -= dt
	if _strafe_left <= 0.0:
		_strafe = [-1.0, 0.0, 1.0][_rng.randi() % 3]
		_strafe_left = _rng.randf_range(0.6, 1.6)
		if _crouch:
			_strafe = 0.0
	var dir := to.normalized() if d > 0.01 else Vector3.FORWARD
	var side := dir.cross(Vector3.UP)
	var want := side * _strafe
	if d > FAR:
		want += dir
	elif d < NEAR:
		want -= dir
	if want.length() < 0.1:
		return Vector3.INF
	return me + want.normalized() * 2.0


## The nearest spot round the bot where crouching hides it from the player and standing up
## shows the player (INF: none).
func _find_cover() -> Vector3:
	var me := body.global_position
	var best := Vector3.INF
	var best_d := INF
	for ring: float in COVER_RINGS:
		if ring > best_d:
			break
		for k in COVER_DIRECTIONS:
			# (A spot found on this ring already: the rest of it can't be nearer; each look is a
			# few rays, and going on round was over a millisecond of a bot's thinking.)
			if ring >= best_d:
				break
			var a := (float(k) + 0.5 * (int(ring) % 2)) / COVER_DIRECTIONS * TAU
			var spot := me + Vector3(sin(a), 0.0, cos(a)) * ring
			# Not across the open towards the player.
			if spot.distance_to(last_known) < me.distance_to(last_known) - ring * 0.5 - 1.0:
				continue
			# The way there must be clear, and the spot must hide and allow a shot.
			if not _clear.call(me + Vector3(0, 0.5, 0), spot + Vector3(0, 0.5, 0)):
				continue
			if _covers(spot):
				best = spot
				best_d = ring
	return best


## True when `spot` is cover from the player (_cover_kind).
func _covers(spot: Vector3) -> bool:
	return _cover_kind(spot) != 0


## What `spot` is as cover from where the player was: 2, low cover (a crouched head behind
## something, a standing eye not); -1 or 1, a corner (a standing eye behind something, the eye leaned
## out to that side not); 0, none.
func _cover_kind(spot: Vector3) -> int:
	var eye := last_known + Vector3(0, 1.5, 0)
	var stand := spot + Vector3(0, PEEK_HEIGHT, 0)
	if _clear.call(eye, stand):
		return 2 if not _clear.call(eye, spot + Vector3(0, HIDDEN_HEIGHT, 0)) else 0
	var to := last_known - spot
	var yaw := atan2(-to.x, -to.z)
	for side: int in [1, -1]:
		if _clear.call(eye, stand + FpsMovement.lean_offset(yaw, float(side))):
			return side
	return 0


func _aim_point() -> Vector3:
	if target == null:
		return last_known + Vector3(0, 1.3, 0)
	var chest := target.global_position + Vector3(0, target.eye_height() - 0.3, 0)
	if not _visible:
		chest = last_known + Vector3(0, 1.3, 0)
	# A bullet that flies (WeaponData.bullet_speed): led by where the target will be when it
	# gets there, and lifted by its fall (as a player has to; the bot's DMR shots fell short).
	var speed := body.weapon.data.bullet_speed if body.weapon else 0.0
	if speed > 0.0 and _visible:
		var flight := chest.distance_to(body.eye_position()) / speed
		chest += Vector3(target.velocity.x, 0.0, target.velocity.z) * flight + Vector3(0.0, 0.5 * 9.8 * flight * flight, 0.0)
	var to := chest - body.eye_position()
	var yaw := atan2(-to.x, -to.z) + _aim_error.x + _sway.x + _kick.x
	var pitch := atan2(to.y, Vector2(to.x, to.z).length()) + _aim_error.y + _sway.y + _kick.y
	return body.eye_position() + Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD * 10.0


func _desired_yaw() -> float:
	var to := _aim_point() - body.eye_position()
	return atan2(-to.x, -to.z)


# --- Moving and looking -------------------------------------------------------

func _turn_towards(point: Vector3, dt: float, fast: bool) -> void:
	var to := point - body.eye_position()
	if to.length() < 0.01:
		return
	var yaw := atan2(-to.x, -to.z)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length())
	var step := TURN_SPEED * dt * (1.0 if fast else 0.5)
	var dy := wrapf(yaw - _yaw, -PI, PI)
	_yaw = wrapf(_yaw + clampf(dy, -step, step), -PI, PI)
	_pitch += clampf(pitch - _pitch, -step, step)


## Local move input towards a world point, with a sidestep when the body has been stuck.
func _move_towards(point: Vector3, dt: float) -> Vector2:
	var me := body.global_position
	var to := point - me
	to.y = 0.0
	if to.length() < 0.05:
		return Vector2.ZERO
	var dir := to.normalized()
	var moved := Vector2(me.x - _last_pos.x, me.z - _last_pos.z).length()
	_last_pos = me
	_stuck = _stuck + dt if moved < 0.4 * dt else maxf(_stuck - dt, 0.0)
	if _stuck > 0.6:
		_sidestep = _rng.randf_range(0.6, 1.2) * (1.0 if _rng.randf() < 0.5 else -1.0)
		_stuck = 0.0
	if _sidestep != 0.0:
		dir = (dir + dir.cross(Vector3.UP) * signf(_sidestep) * 1.5).normalized()
		_sidestep = move_toward(_sidestep, 0.0, dt)
	var local := Basis(Vector3.UP, _yaw).inverse() * dir
	return Vector2(local.x, local.z)


## True when the body has been pushing without moving for a moment (against a wall or a shut door).
func is_blocked() -> bool:
	return _stuck > 0.3


## The next point on the way to the objective while the bot is still away from it (INF: no
## objective, or there).
func _to_objective() -> Vector3:
	var me := body.global_position
	if objective == Vector3.INF or Vector2(objective.x - me.x, objective.z - me.z).length() <= objective_radius * 0.7:
		return Vector3.INF
	# (The way kept must end there: chasing a sound or a last sighting leaves other ways.)
	if _route.is_empty() or Vector2(_route[-1].x - objective.x, _route[-1].z - objective.z).length() > 1.0:
		_goal = objective
		_route = _route_fn.call(me, objective) if _route_fn.is_valid() else [objective]
	return _follow_route()


## Called each think with whether the bot is walking a route it chose (not holding a spot in a
## fight, not healing, not waiting): a bot that gains no ground for JAM_AFTER s makes its way again.
func _unstick(dt: float, routed: bool) -> void:
	var me := body.global_position
	if not routed or _jam_at == Vector3.INF:
		_jam_t = 0.0
		_jam_at = me
		_held = 0.0
		_held_at = me
		return
	_held += dt
	if Vector2(me.x - _held_at.x, me.z - _held_at.z).length() > HELD_NEAR:
		_held = 0.0
		_held_at = me
	elif _held > HELD_AFTER:
		_held = 0.0
		if _way_round():
			_jam_t = 0.0
			_jam_run = 0
			return
	var d := Vector2(me.x - _jam_at.x, me.z - _jam_at.z).length()
	if d > JAM_MOVE:
		_jam_at = me
		_jam_t = 0.0
		if d > JAM_FREE:
			_jam_run = 0
		return
	_jam_t += dt
	if _jam_t < JAM_AFTER:
		return
	_jam_t = 0.0
	_jam_at = me
	_replan()


func _replan() -> void:
	replans += 1
	_jam_run += 1
	var me := body.global_position
	# Held up a short way short of a waypoint (a corner point against a wall: it stood 1.3 m from
	# one for good, the way to it never counted as made): that waypoint is passed, on to the next.
	var passed := false
	while _route.size() > 1 and Vector2(_route[0].x - me.x, _route[0].z - me.z).length() < JAM_SKIP:
		_route.pop_front()
		passed = true
	if passed:
		return
	# Held up a short way short of where it was going, with nothing after it (a patrol's goal on a
	# bench or a cover's sandbags, the bot on top of the thing at 1 m and the goal under it): there.
	# It went back and forth for 70 to 96 s (the walk probe, Riyadh, Dec 19).
	if _route.size() <= 1 and state == State.PATROL:
		var end: Vector3 = _route[0] if _route.size() == 1 else _goal
		if end != Vector3.INF and Vector2(end.x - me.x, end.z - me.z).length() < JAM_SKIP:
			_route.clear()
			_jam_run = 0
			return
	var goal := _goal
	if not _route.is_empty():
		goal = _route[-1]
	if state != State.PATROL and objective != Vector3.INF and _to_objective() != Vector3.INF:
		goal = objective
	if goal == Vector3.ZERO or goal == Vector3.INF:
		_route.clear()
		return
	if _jam_run >= 3 and state == State.PATROL:
		# Three times: that place is not for reaching; another patrol goal.
		_jam_run = 0
		_route.clear()
		return
	# Hunting a sound or a last sighting: held up with only that place left and it on another floor
	# (a roof 11 m up, the way to it not known), or three times running anyway: it is not for
	# reaching; the bot looks round from where it got to, then goes back to its rounds (the QA
	# op100, Baghdad, Dec 21: one stood three minutes under a roof spot 22 m off).
	if state == State.INVESTIGATE or state == State.SEARCH:
		var other_floor := _route.size() <= 1 and absf(goal.y - me.y) > CLIMB_STRAIGHT
		if _jam_run >= 3 or (other_floor and _jam_run >= 1):
			_jam_run = 0
			_route.clear()
			return
	if _jam_run >= 2:
		# Twice running: step aside, and straight for it first.
		_sidestep = _rng.randf_range(1.0, 2.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
		_unjam_left = JAM_JUMP
		# Out to where it is open (the way it was given may start beyond a wall it is pinned by),
		# and the way to the goal made again from there.
		var out := _open_spot()
		_route = [out] + (_route_fn.call(out, goal) if _route_fn.is_valid() else [goal]) if out != Vector3.INF else [goal]
	else:
		_route = _route_fn.call(me, goal) if _route_fn.is_valid() else [goal]
	_goal = goal
	_wait = 0.0


## Round what holds it up: of the open ground on every side, the spot from which the way on starts
## in clear view, the nearest to where it is going. (Its sidesteps against a kiosk in Cairo took it
## 2 m either way and counted as getting on: a bot stood there most of a match, the mode probe,
## 2026-12-25.) False: none, or no way being walked.
func _way_round() -> bool:
	if _route.is_empty() or not _clear.is_valid() or not _route_fn.is_valid():
		return false
	var me := body.global_position
	var goal: Vector3 = _route[-1]
	var best: Array = []
	var best_len := INF
	for k in COVER_DIRECTIONS:
		var dir := Vector3(cos(TAU * k / COVER_DIRECTIONS), 0.0, sin(TAU * k / COVER_DIRECTIONS))
		for r: float in [6.0, 12.0]:
			var spot := me + dir * r
			if not _seen_low(me, spot + dir):
				break
			var way: Array = _route_fn.call(spot, goal)
			if way.is_empty() or not _seen_low(spot, way[0]):
				continue
			var length := r + spot.distance_to(way[0])
			for i in range(1, way.size()):
				length += (way[i - 1] as Vector3).distance_to(way[i])
			if length < best_len:
				best_len = length
				best = [spot] + way
	if best.is_empty():
		return false
	replans += 1
	_route = best
	_goal = goal
	_wait = 0.0
	return true


## Nothing standing between two places at the height of a knee or of a chest.
func _seen_low(a: Vector3, b: Vector3) -> bool:
	return _clear.call(a + Vector3(0.0, 0.4, 0.0), b + Vector3(0.0, 0.4, 0.0)) \
			and _clear.call(a + Vector3(0.0, 1.1, 0.0), b + Vector3(0.0, 1.1, 0.0))


## The way out of a tight spot: a point on the longest clear line from the bot, over ESCAPE_MIN m
## away and not towards where it was heading (INF: none clear).
func _open_spot() -> Vector3:
	if not _clear.is_valid():
		return Vector3.INF
	var me := body.global_position
	var from := me + Vector3(0.0, 0.9, 0.0)
	var heading := Vector3.ZERO
	if not _route.is_empty():
		heading = (_route[0] - me) * Vector3(1, 0, 1)
	var best := Vector3.INF
	var best_len := ESCAPE_MIN
	for k in COVER_DIRECTIONS:
		var dir := Vector3(cos(TAU * k / COVER_DIRECTIONS), 0.0, sin(TAU * k / COVER_DIRECTIONS))
		if heading.length() > 0.1 and dir.dot(heading.normalized()) > 0.5:
			continue
		var reach := 0.0
		for r in [3.0, 6.0, 10.0, 15.0]:
			if not _clear.call(from, from + dir * r):
				break
			reach = r
		if reach > best_len:
			best_len = reach
			best = me + dir * reach * 0.8
	return best


## How near a patrol's last point counts as there: a patrol goal beside a crate or a cover's
## sandbags left the bot on top of it at 1 m, 2 m short, walking into it (the walk probe, Riyadh,
## Dec 19: 70 to 100 s at one place); a patrol goal is a place to stroll to, not a mark to stand on.
const PATROL_THERE := 2.6
func _follow_route() -> Vector3:
	var me := body.global_position
	while not _route.is_empty():
		var p: Vector3 = _route[0]
		var there := PATROL_THERE if _route.size() == 1 and state == State.PATROL else 1.2
		if _route.size() == 1 and absf(p.y - me.y) > CLIMB_STRAIGHT:
			there = maxf(there, UNDER_THERE)
		if Vector2(p.x - me.x, p.z - me.z).length() > there:
			return p
		_route.pop_front()
	return Vector3.INF


## A patrol goal it has no way to (the route only the goal itself, far off, a wall between: it
## walked into the wall, chose another goal the same way, and stood 2.5 min in Cairo, the QA
## FFA, Dec 21): up to PATROL_TRIES goals tried for one with a way or in plain walk; none, the
## nearest patrol point in plain sight within PATROL_SEEN m.
const PATROL_TRIES := 5
const PATROL_SEEN := 40.0
func _new_patrol_goal(patrol: PackedVector3Array, route: Callable) -> void:
	if patrol.is_empty():
		return
	var me := body.global_position
	for i in PATROL_TRIES:
		_goal = patrol[_rng.randi() % patrol.size()]
		_route = route.call(me, _goal) if route.is_valid() else [_goal]
		if not route.is_valid() or not _clear.is_valid() or _route.size() > 1 or _walkable(me, _goal):
			return
	var eye := me + Vector3(0.0, 0.9, 0.0)
	var best := Vector3.INF
	var best_d := PATROL_SEEN
	for q: Vector3 in patrol:
		var d := q.distance_to(me)
		if d > 3.0 and d < best_d and _clear.call(eye, q + Vector3(0.0, 0.9, 0.0)):
			best = q
			best_d = d
	if best != Vector3.INF:
		_goal = best
		_route = [best]


## Whether `to` is near enough or in plain sight to walk straight at.
func _walkable(from: Vector3, to: Vector3) -> bool:
	if Vector2(to.x - from.x, to.z - from.z).length() < STRAIGHT_WITHIN:
		return true
	return _clear.call(from + Vector3(0.0, 0.9, 0.0), to + Vector3(0.0, 0.9, 0.0))


func _set_state(s: State) -> void:
	if s == state:
		return
	state = s
	_wait = 0.0
	_fire_left = 0.0
	_cover = Vector3.INF
	_cover_check = 0.0
	_hiding = false
	if s == State.INVESTIGATE or s == State.SEARCH:
		# Close by, straight at it (through a shut door, which it opens on the way: the streets'
		# ways know nothing of the house it is in); further, along the streets, as to anywhere else
		# (straight, Riyadh's bots stood at Masmak's south wall, a player last seen in its courtyard).
		var far := Vector2(last_known.x - body.global_position.x, last_known.z - body.global_position.z).length() > STRAIGHT_WITHIN \
				or absf(last_known.y - body.global_position.y) > CLIMB_STRAIGHT
		_route = _route_fn.call(body.global_position, last_known) if far and _route_fn.is_valid() else [last_known]
	elif s == State.PATROL:
		# (The fight is over: nobody is the enemy it is on. Kept, a bot that had fought once was
		# never again sent after anyone, nor went for a gun, a vest or a fallen mate, all of which
		# ask for a bot with no target: the mode probe, 2026-12-25.)
		target = null
		_route.clear()
