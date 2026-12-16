extends SceneTree
## Movement integration test: a real NetPlayer in a small physics world (floor, a 1 m crate, a
## 2.4 m wall), driven one input frame per tick as the server drives it. Checks the slide, prone,
## lean (eye and hitbox) and vault/mantle rules, and that a snapshot carries the new state.
##   godot --headless --path . --script res://tests/run_movement_tests.gd
## Exits with code 1 on any failure. Range scripts are loaded at run time (this script is
## compiled before the autoloads exist).

const DT := 1.0 / 60.0

var _failures: PackedStringArray = []
var _checks := 0
var _world: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	_box(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	# A crate 1 m high, 1.2 m deep, 6 m north of the origin; a tall wall further east.
	_box(Vector3(0, 0.5, -6.6), Vector3(3, 1.0, 1.2))
	_box(Vector3(20, 1.2, -6.6), Vector3(3, 2.4, 1.2))
	# A 1.9 m wall to climb, further east.
	_box(Vector3(40, 0.95, -6.6), Vector3(3, 1.9, 1.2))
	await physics_frame
	await physics_frame
	var cfg := BalanceConfig.new()

	# Slide: sprint, then crouch: faster than running for a moment, then it bleeds off.
	var p := await _player(Vector3(-30, 0.05, 30))
	_hold(p, Vector2(0, -1), NetInput.SPRINT, 1.0)
	var sprint_speed := _flat(p)
	_hold(p, Vector2(0, -1), NetInput.SPRINT | NetInput.CROUCH, 0.2)
	check(p.slide_left > 0.0 and _flat(p) > cfg.run_speed, "crouching from a sprint slides (%.1f m/s after 0.2 s, sprint %.1f)" % [_flat(p), sprint_speed])
	check(p.crouching and p.eye_height() == p.EYE_CROUCH, "a slide is low")
	check(p.stance() == FpsMovement.SLIDE, "sliding: its own stance, for where it can be hit")
	var seen := await _player(Vector3(-40, 0.05, 30))
	seen.set_state(p.snapshot())
	check(seen.crouching and seen.stance() == FpsMovement.SLIDE, "a snapshot carries the slide, drawn crouched (not standing)")
	_hold(p, Vector2(0, -1), NetInput.CROUCH, 1.2)
	check(p.slide_left == 0.0 and _flat(p) <= cfg.crouch_speed + 0.3, "the slide ends in a crouch walk (%.1f m/s)" % _flat(p))

	# Prone: slow, low eye, and a standing-height shot passes over the body.
	p = await _player(Vector3(-30, 0.05, 10))
	_hold(p, Vector2(0, -1), NetInput.PRONE, 1.0)
	check(p.prone and p.stance() == FpsMovement.PRONE, "Z puts the player prone")
	check(absf(_flat(p) - FpsMovement.PRONE_SPEED) < 0.15, "prone crawls at about %.1f m/s (%.2f)" % [FpsMovement.PRONE_SPEED, _flat(p)])
	check(p.eye_height() == p.EYE_PRONE, "the eye is low when prone")
	var feet: Vector3 = p.global_position
	var chest := Hitscan.hit_pose(feet + Vector3(0, 1.2, 5), Vector3(0, 0, -1), feet, FpsMovement.PRONE, p.yaw, 0.0, 50.0)
	var low := Hitscan.hit_pose(feet + Vector3(3, 0.2, 0), Vector3(-1, 0, 0), feet, FpsMovement.PRONE, p.yaw, 0.0, 50.0)
	check(chest.is_empty() and not low.is_empty(), "a chest-high shot misses a prone player, a low one hits")
	var copy := await _player(Vector3(-40, 0.05, 10))
	copy.set_state(p.snapshot())
	check(copy.prone and copy.stance() == FpsMovement.PRONE, "a snapshot carries the prone stance")

	# Lean right: the eye and the head move to the right (+X when facing -Z).
	p = await _player(Vector3(-30, 0.05, -10))
	_hold(p, Vector2.ZERO, NetInput.LEAN_RIGHT, 0.5)
	var eye: Vector3 = p.eye_position() - p.global_position
	check(is_equal_approx(p.lean, 1.0) and eye.x > FpsMovement.LEAN_OFFSET * 0.9, "Q/E lean moves the eye sideways (%.2f m)" % eye.x)
	feet = p.global_position
	var at_head := feet + Vector3(FpsMovement.LEAN_OFFSET, Hitscan.HEAD_STAND - 0.08, 5)
	var hit := Hitscan.hit_pose(at_head, Vector3(0, 0, -1), feet, FpsMovement.STAND, p.yaw, p.lean, 50.0)
	check(not hit.is_empty() and hit["head"], "the leaning head is where the eye is")
	_hold(p, Vector2(0, -1), NetInput.SPRINT | NetInput.LEAN_RIGHT, 0.5)
	check(p.lean < 0.2, "no leaning while sprinting (%.2f)" % p.lean)

	# A jump on open ground rises about half a metre (a soldier with kit; it was 1.08 m, "unreal" to
	# the owner), and a jog with the stick right forward is the config's run speed.
	p = await _player(Vector3(-60, 0.05, 30))
	var ground_y: float = p.global_position.y
	_hold(p, Vector2.ZERO, 0, 0.2)
	_hold(p, Vector2.ZERO, NetInput.JUMP, DT)
	var apex := ground_y
	for i in 60:
		_hold(p, Vector2.ZERO, 0, DT)
		apex = maxf(apex, p.global_position.y)
	check(apex - ground_y > 0.4 and apex - ground_y < 0.65, "a jump rises about half a metre (%.2f m)" % (apex - ground_y))
	_hold(p, Vector2(0, -1), 0, 2.0)
	check(absf(_flat(p) - cfg.run_speed) < 0.1 and cfg.run_speed < 4.0 and cfg.sprint_speed < 6.0, "a jog runs at %.1f m/s, a sprint is %.1f" % [_flat(p), cfg.sprint_speed])

	# Vault: jump facing the 1 m crate climbs onto it; the 2.4 m wall cannot be climbed. (A 0.4 s
	# run-up: at the jog's 3.8 m/s, 0.3 s left the player at the edge of the reach.)
	p = await _player(Vector3(0, 0.05, -4.0))
	_hold(p, Vector2(0, -1), 0, 0.4)
	_hold(p, Vector2(0, -1), NetInput.JUMP, 0.05)
	check(p.vault_left > 0.0, "jumping at the crate starts a vault (%.1f m from it)" % (p.global_position.z + 6.0))
	_hold(p, Vector2.ZERO, 0, 0.6)
	check(absf(p.global_position.y - 1.0) < 0.1 and p.global_position.z < -6.0, "the vault ends on top of the crate (y %.2f, z %.2f)" % [p.global_position.y, p.global_position.z])
	p = await _player(Vector3(20, 0.05, -4.0))
	_hold(p, Vector2(0, -1), 0, 0.4)
	_hold(p, Vector2(0, -1), NetInput.JUMP, 0.05)
	_hold(p, Vector2.ZERO, 0, 1.0)
	check(p.vault_left == 0.0 and p.global_position.y < 0.3, "a 2.4 m wall cannot be climbed (y %.2f)" % p.global_position.y)
	p = await _player(Vector3(40, 0.05, -4.0))
	_hold(p, Vector2(0, -1), 0, 0.4)
	_hold(p, Vector2(0, -1), NetInput.JUMP, 0.05)
	var climb_time: float = p.vault_total
	_hold(p, Vector2.ZERO, 0, 1.2)
	check(climb_time > FpsMovement.VAULT_TIME and absf(p.global_position.y - 1.9) < 0.1 and p.global_position.z < -6.0, "a 1.9 m wall is climbed by the hands, slower (%.2f s, y %.2f)" % [climb_time, p.global_position.y])

	# A two-floor open house: in at the door, up the stair inside to the upper floor.
	var spec := {"w": 9.0, "d": 11.0, "floors": 2, "plaster": 0, "stairs": false, "door_x": 1.5, "shared": [], "open": true}
	var house_at := Vector3(60, 0, 60)
	NajdiHouse.build(_world, null, Transform3D(Basis(), house_at), spec)
	await physics_frame
	p = await _player(house_at + Vector3(1.5, 0.05, 7.0))
	_hold(p, Vector2(0, -1), 0, 2.2)
	check(p.global_position.z < house_at.z + 2.5 and p.global_position.y < 0.3, "walks in through the doorway (z %.1f)" % (p.global_position.z - house_at.z))
	var st := NajdiHouse._inner_stair(9.0, 11.0)
	p = await _player(house_at + Vector3((st["x0"] + st["x1"]) * 0.5, 0.05, st["z0"] + 0.4))
	_hold(p, Vector2(0, -1), 0, 3.0)
	check(p.global_position.y > NajdiHouse.FLOOR_H - 0.15, "walks up the stair inside to the upper floor (y %.2f)" % p.global_position.y)
	_hold(p, Vector2(1, 0), 0, 1.5)
	check(p.global_position.y > NajdiHouse.FLOOR_H - 0.15 and p.global_position.x > house_at.x - 1.0, "and walks about up there (y %.2f, x %.1f)" % [p.global_position.y, p.global_position.x - house_at.x])
	# Beside the opening (half way along it), walking towards it: stopped by the rail.
	p = await _player(house_at + Vector3(0.0, NajdiHouse.FLOOR_H + 0.05, (st["z0"] + st["z1"]) * 0.5))
	_hold(p, Vector2(-1, 0), 0, 2.5)
	check(p.global_position.y > NajdiHouse.FLOOR_H - 0.15 and p.global_position.x - house_at.x > st["x1"], "the rail keeps a player from falling into the stair opening (y %.2f, x %.2f, rail at %.2f)" % [p.global_position.y, p.global_position.x - house_at.x, st["x1"]])

	# Diving through a window of the house: from outside the back wall in, and back out.
	var wins := NajdiHouse._windows(spec, 9.0, 11.0, false)
	var back_win: Array = []
	for wn: Array in wins:
		if wn[0] == 2 and wn[2] == 0:
			back_win = wn
	check(not back_win.is_empty(), "the test house has a ground-floor window at the back")
	if not back_win.is_empty():
		# Face 2 is -Z (house space): its offset runs along -X.
		var wx: float = -float(back_win[1])
		p = await _player(house_at + Vector3(wx, 0.05, -5.5 - 1.0))
		p.yaw = PI
		_hold_yaw(p, Vector2(0, -1), 0, 0.25, PI)
		_hold_yaw(p, Vector2(0, -1), NetInput.JUMP, 0.05, PI)
		var dove: bool = p.vault_left > 0.0 and p.vault_dive
		var mid_prone := false
		for k in 50:
			_hold_yaw(p, Vector2.ZERO, 0, DT, PI)
			if p.vault_left > 0.0:
				mid_prone = mid_prone or p.prone
		check(dove and mid_prone, "jumping at the window dives through it, body level")
		var inside: Vector3 = p.global_position - house_at
		check(inside.z > -5.5 + NajdiHouse.WALL_T + 0.2 and p.global_position.y < 0.3, "and lands inside the house (z %.2f, y %.2f)" % [inside.z, p.global_position.y])
		# Back out the same window.
		p.global_position = house_at + Vector3(wx, 0.05, -5.5 + NajdiHouse.WALL_T + 0.8)
		await physics_frame
		_hold_yaw(p, Vector2(0, -1), 0, 0.1, 0.0)
		_hold_yaw(p, Vector2(0, -1), NetInput.JUMP, 0.05, 0.0)
		_hold_yaw(p, Vector2.ZERO, 0, 1.0, 0.0)
		check(p.global_position.z - house_at.z < -5.5 - 0.2, "and out again from inside (z %.2f)" % (p.global_position.z - house_at.z))
		# A plain wall is not a window: a jump at it does nothing.
		p = await _player(house_at + Vector3(4.5 + 0.8, 0.05, 2.0))
		_hold_yaw(p, Vector2(0, -1), NetInput.JUMP, 0.05, PI * 0.5)
		check(p.vault_left == 0.0, "a jump at a plain wall is not a dive")

	# How a spot sounds: inside the house, under a roof on posts (open sides), in the open.
	_box(Vector3(-60, 3.6, 60), Vector3(8, 0.1, 8))
	await physics_frame
	var space := _world.get_world_3d().direct_space_state
	check(Ambience.classify(space, house_at + Vector3(0, 1.6, 0)) == "inside", "inside the house sounds inside")
	check(Ambience.classify(space, house_at + Vector3(1.5, 1.6, 4.0)) == "inside", "just inside the door it sounds inside too")
	check(Ambience.classify(space, house_at + Vector3(2.0, NajdiHouse.FLOOR_H + 1.6, -3.0)) == "inside", "upstairs sounds inside")
	check(Ambience.classify(space, Vector3(-60, 1.6, 60)) == "covered", "under a roof with open sides sounds covered")
	check(Ambience.classify(space, Vector3(-60, 1.6, -60)) == "open", "the open field sounds open")

	# The ground underfoot: running on road (the untagged floor), on a patch tagged sand, and on
	# that sand where a city street runs (RoadGrid: the city's ground is one sand collider).
	var sand := _box(Vector3(70, 0.01, 70), Vector3(40, 0.02, 40))
	sand.set_meta("surface", RangeFx.Surface.SAND)
	await physics_frame
	var road_runner := await _player(Vector3(70, 0.1, -40))
	_hold(road_runner, Vector2(0, -1), 0, 2.0)
	var sand_runner := await _player(Vector3(60, 0.1, 85))
	_hold(sand_runner, Vector2(0, -1), 0, 2.0)
	var street_runner := await _player(Vector3(80, 0.1, 85))
	# (The grid kept: a Callable does not keep its object alive, as the Range keeps its `roads`.)
	var grid := RoadGrid.from_streets([{"pts": [[80.0, 90.0], [80.0, 50.0]], "width": 8.0}])
	street_runner.road_at = grid.is_road
	_hold(street_runner, Vector2(0, -1), 0, 2.0)
	check(absf(_flat(road_runner) - cfg.run_speed) < 0.1, "running on road: %.2f m/s" % _flat(road_runner))
	check(absf(_flat(sand_runner) - cfg.run_speed * 0.86) < 0.1, "on sand: %.2f m/s (0.86 of it)" % _flat(sand_runner))
	check(absf(_flat(street_runner) - cfg.run_speed) < 0.1, "on a city street over the sand ground: %.2f m/s, road" % _flat(street_runner))

	# The slope (PROJECT_NOTES.md, natural ground): up a 1-in-6 sand ramp slower, down it a little faster.
	# (Its lower half is under the floor: the climber starts on the upper.)
	var ramp := _box(Vector3(-40, 0.0, 80), Vector3(8, 0.4, 40))
	ramp.rotation.x = atan(1.0 / 6.0)
	ramp.set_meta("surface", RangeFx.Surface.SAND)
	await physics_frame
	var climber := await _player(Vector3(-40, 2.0, 76))
	_hold(climber, Vector2.ZERO, 0, 0.3)
	_hold(climber, Vector2(0, -1), 0, 1.0)
	var up_speed: float = _flat(climber)
	var descender := await _player(Vector3(-38, 4.5, 68))
	_hold_yaw(descender, Vector2.ZERO, 0, 0.3, PI)
	_hold_yaw(descender, Vector2(0, -1), 0, 1.0, PI)
	var down_speed: float = _flat(descender)
	# (On sand too: its share as well.)
	var want_up: float = cfg.run_speed * 0.86 * FpsMovement.slope_speed(cfg, Vector3(0, 1, 1.0 / 6.0).normalized(), Vector3(0, 0, -1))
	var want_down: float = cfg.run_speed * 0.86 * FpsMovement.slope_speed(cfg, Vector3(0, 1, 1.0 / 6.0).normalized(), Vector3(0, 0, 1))
	check(absf(up_speed - want_up) < 0.15, "running up a 1-in-6 ramp: %.2f m/s over the ground (about %.2f)" % [up_speed, want_up])
	check(absf(down_speed - want_down) < 0.2, "and down it: %.2f m/s (about %.2f)" % [down_speed, want_down])

	# The effort of the ground (BalanceConfig.surfaces "stamina", uphill_stamina): the same sprint
	# for 1.5 s costs a road's stamina x1.25 on sand, and x(1 + 0.1667 x 2.0) more up a 1-in-6 ramp.
	var sprint_road := await _player(Vector3(110, 0.1, 0))
	_hold(sprint_road, Vector2(0, -1), NetInput.SPRINT, 1.5)
	var sprint_sand := await _player(Vector3(60, 0.1, 88))
	_hold(sprint_sand, Vector2(0, -1), NetInput.SPRINT, 1.5)
	var sprint_up := await _player(Vector3(-40, 2.0, 76))
	_hold(sprint_up, Vector2.ZERO, 0, 0.3)
	sprint_up.stamina = sprint_up.cfg.fight_stamina
	_hold(sprint_up, Vector2(0, -1), NetInput.SPRINT, 1.5)
	var cost_road: float = cfg.fight_stamina - sprint_road.stamina
	var cost_sand: float = cfg.fight_stamina - sprint_sand.stamina
	var cost_up: float = cfg.fight_stamina - sprint_up.stamina
	check(cost_road > 1.0 and absf(cost_sand / cost_road - 1.25) < 0.05, "a sprint on sand costs %.2f against %.2f on road (x%.2f, want 1.25)" % [cost_sand, cost_road, cost_sand / cost_road])
	# (The first ticks of a sprint, under 1 m/s, cost nothing and the floor's tilt is read after the
	# first step: the measured share lands a little under the rule's 1.333.)
	var up_want := 1.0 + (1.0 / 6.0) * cfg.uphill_stamina
	check(cost_up / cost_sand > 1.2 and cost_up / cost_sand < up_want + 0.05, "and %.2f up a 1-in-6 sand ramp (x%.2f of the flat sand's, the rule says %.2f)" % [cost_up, cost_up / cost_sand, up_want])

	# The other grounds of a city (RoadGrid: a park, a rock outcrop, a gravel lot, the shallows of a
	# water, all on the one sand collider): the speed and the effort of each, as PROJECT_NOTES.md's table
	# (grass 0.95 / 1.00, gravel 0.95 / 1.05, rock 0.90 / 1.15, shallow water 0.70 / 1.30), decided by
	# the server's simulation; a second body (the client's prediction) fed the same frames lands the same.
	var city_ground := _box(Vector3(70, 0.01, 75), Vector3(90, 0.02, 80))
	city_ground.set_meta("surface", RangeFx.Surface.SAND)
	await physics_frame
	var wade := func(x: float, z: float) -> bool: return x > 88.0 and x < 96.0 and z > 40.0 and z < 108.0
	var grounds := RoadGrid.from_map({"streets": [], "grounds": [
		{"poly": [[34.0, 40.0], [44.0, 40.0], [44.0, 108.0], [34.0, 108.0]], "kind": "grass"},
		{"poly": [[46.0, 40.0], [56.0, 40.0], [56.0, 108.0], [46.0, 108.0]], "kind": "rock"},
		{"poly": [[100.0, 40.0], [108.0, 40.0], [108.0, 108.0], [100.0, 108.0]], "kind": "gravel"}]},
		Vector2(200, 200), wade, null, 1.0)
	var kinds := {"grass": [39.0, 0.95, 1.0], "rock": [51.0, 0.9, 1.15], "gravel": [104.0, 0.95, 1.05], "water": [92.0, 0.7, 1.3]}
	for kind: String in kinds:
		var k: Array = kinds[kind]
		check(grounds.surface_at(k[0], 100.0) == kind, "the grid reads %s where the test runs" % kind)
		var server := await _player(Vector3(k[0], 0.1, 105))
		var client := await _player(Vector3(k[0] + 2.0, 0.1, 105))
		server.ground_at = grounds.surface_at
		client.ground_at = grounds.surface_at
		_hold(server, Vector2(0, -1), 0, 2.0)
		_hold(client, Vector2(0, -1), 0, 2.0)
		check(absf(_flat(server) - cfg.run_speed * float(k[1])) < 0.1, "running on %s: %.2f m/s (%.2f of the run)" % [kind, _flat(server), float(k[1])])
		check(absf(_flat(client) - _flat(server)) < 0.01, "the client predicting %s runs the same (%.2f m/s)" % [kind, _flat(client)])
		var tired := await _player(Vector3(k[0] - 2.0, 0.1, 105))
		tired.ground_at = grounds.surface_at
		_hold(tired, Vector2(0, -1), NetInput.SPRINT, 1.5)
		var cost: float = cfg.fight_stamina - tired.stamina
		check(cost > 1.0 and absf(cost / cost_road - float(k[2])) < 0.06, "a sprint on %s costs %.2f against %.2f on road (x%.2f, want %.2f)" % [kind, cost, cost_road, cost / cost_road, float(k[2])])
	# A sand-tagged ground with no grid answer (an untouched sand patch): still sand.
	var bare_sand := await _player(Vector3(60, 0.1, 100))
	bare_sand.ground_at = grounds.surface_at
	_hold(bare_sand, Vector2(0, -1), 0, 2.0)
	check(absf(_flat(bare_sand) - cfg.run_speed * 0.86) < 0.1, "sand off the other grounds is still sand: %.2f m/s" % _flat(bare_sand))

	# The wind (PROJECT_NOTES.md): a 17 m/s gale blowing to -Z slows a run into it (+Z) by 32%, helps one with
	# it by 6%, does not touch one across it, and is kept off by a roof over the head.
	var gale := Vector2(0, -cfg.wind_max_speed)
	var wind_into := await _player(Vector3(-100, 0.1, -80))
	wind_into.wind = gale
	_hold_yaw(wind_into, Vector2(0, -1), 0, 2.0, PI)
	var wind_with := await _player(Vector3(-96, 0.1, -80))
	wind_with.wind = gale
	_hold_yaw(wind_with, Vector2(0, -1), 0, 2.0, 0.0)
	var wind_across := await _player(Vector3(-92, 0.1, -80))
	wind_across.wind = gale
	_hold_yaw(wind_across, Vector2(0, -1), 0, 2.0, PI * 0.5)
	_box(Vector3(-84, 4.0, -70), Vector3(6, 0.2, 40))
	await physics_frame
	var wind_roofed := await _player(Vector3(-84, 0.1, -80))
	wind_roofed.wind = gale
	_hold_yaw(wind_roofed, Vector2(0, -1), 0, 2.0, PI)
	check(absf(_flat(wind_into) - cfg.run_speed * 0.68) < 0.12, "running into a full gale: %.2f m/s (0.68 of %.2f)" % [_flat(wind_into), cfg.run_speed])
	check(absf(_flat(wind_with) - cfg.run_speed * 1.06) < 0.12, "with it: %.2f m/s (1.06 of it)" % _flat(wind_with))
	check(absf(_flat(wind_across) - cfg.run_speed) < 0.12, "across it: %.2f m/s, untouched" % _flat(wind_across))
	check(absf(_flat(wind_roofed) - cfg.run_speed) < 0.12, "into it under a roof: %.2f m/s, untouched" % _flat(wind_roofed))
	# Its wind rides the own state: the ack, then x and z of the wind.
	var own: Array = wind_into.snapshot()
	own.append(7)
	own.append(gale.x)
	own.append(gale.y)
	var heard := await _player(Vector3(-100, 0.1, -60))
	heard.set_state(own)
	check(heard.wind == gale, "the server's wind comes with a player's own state")

	# Swimming (PROJECT_NOTES.md): in deep water 42% of a run's speed, lying (for the hit boxes), no jump, no
	# sprint, the weapon silent, the stamina draining; out of breath, drowning; ashore, none of it.
	var pond := func(x: float, z: float) -> bool: return x < -85.0 and z > 30.0
	var swimmer := await _player(Vector3(-95, 0.1, 90))
	swimmer.water_at = pond
	_hold(swimmer, Vector2(0, -1), NetInput.SPRINT | NetInput.JUMP, 1.5)
	check(swimmer.swimming and absf(_flat(swimmer) - cfg.run_speed * 0.42) < 0.1, "in deep water a sprint with a jump swims at %.2f m/s (0.42 of %.2f)" % [_flat(swimmer), cfg.run_speed])
	check(swimmer.stance() == FpsMovement.PRONE and swimmer.velocity.y <= 0.0 and not swimmer.sprinting, "lying in it, no jump, no sprint")
	var shots := 0
	for i in 30:
		var fire := NetInput.new()
		fire.seq = 100 + i
		fire.move = Vector2(0, -1)
		fire.buttons = NetInput.FIRE
		shots += (swimmer.simulate(fire, DT)["shots"] as Array).size()
	check(shots == 0, "no shot fired in the water (%d in half a second holding fire)" % shots)
	var before: float = swimmer.stamina
	_hold(swimmer, Vector2(0, -1), 0, 2.0)
	check(before - swimmer.stamina > 8.0 and before - swimmer.stamina < 11.0 and not swimmer.drowning(), "swimming drains %.1f stamina in 2 s (5 a second)" % (before - swimmer.stamina))
	swimmer.stamina = 0.0
	_hold(swimmer, Vector2(0, -1), 0, 0.2)
	check(swimmer.drowning(), "at no stamina the body is drowning")
	var treader := await _player(Vector3(-93, 0.1, 80))
	treader.water_at = pond
	_hold(treader, Vector2.ZERO, 0, 0.5)
	var tread_before: float = treader.stamina
	_hold(treader, Vector2.ZERO, 0, 2.0)
	check(absf((tread_before - treader.stamina) - 2.0 * cfg.swim_stamina_per_sec * cfg.swim_tread_share) < 0.5, "treading water drains %.1f in 2 s (40%% of swimming)" % (tread_before - treader.stamina))
	var walker := await _player(Vector3(-80, 0.1, 90))
	walker.water_at = pond
	_hold(walker, Vector2(0, -1), 0, 1.5)
	check(not walker.swimming and absf(_flat(walker) - cfg.run_speed) < 0.1 and not walker.drowning(), "on the bank: running, %.2f m/s" % _flat(walker))
	swimmer.global_position = Vector3(-80, 0.1, 80)
	_hold(swimmer, Vector2(0, -1), 0, 1.0)
	check(not swimmer.swimming and not swimmer.drowning(), "out of the water the drowning stops")

	# Injured (PROJECT_NOTES.md): below 30% health a quarter slower; at 40% not.
	var limping := await _player(Vector3(-60, 0.1, -40))
	limping.hp = limping.MAX_HP * 0.25
	_hold(limping, Vector2(0, -1), 0, 1.5)
	var sound := await _player(Vector3(-56, 0.1, -40))
	sound.hp = sound.MAX_HP * 0.4
	_hold(sound, Vector2(0, -1), 0, 1.5)
	check(limping.injured() and absf(_flat(limping) - cfg.run_speed * (1.0 - cfg.injury_speed_penalty)) < 0.1, "at 25%% health, injured: %.2f m/s" % _flat(limping))
	check(not sound.injured() and absf(_flat(sound) - cfg.run_speed) < 0.1, "at 40%%, not: %.2f m/s" % _flat(sound))

	# A reload shows on the body (others see it, a cue to push): the arm move "reload", by how far
	# into it the weapon is.
	var reloader := await _player(Vector3(-52, 0.1, -40))
	reloader.weapon.reload_left = reloader.weapon.data.reload_time * 0.75
	check(reloader._arm_action() == "reload" and absf(reloader._arm_amount() - 0.25) < 0.01, "reloading, the body shows it (%s, %.2f of the way)" % [reloader._arm_action(), reloader._arm_amount()])
	reloader.weapon.reload_left = 0.0
	check(reloader._arm_action() == "", "done: back to holding the weapon")

	# Tactical sprint (Call of Duty's): sprinting with TAC_SPRINT is TAC_SPEED times faster for
	# TAC_TIME, then a plain sprint; the next has to wait TAC_REST; stopping cuts it short; and a
	# snapshot carries it.
	var tac := await _player(Vector3(-80, 0.1, 40))
	_hold(tac, Vector2(0, -1), NetInput.SPRINT, 1.0)
	var plain: float = _flat(tac)
	_hold(tac, Vector2(0, -1), NetInput.SPRINT | NetInput.TAC_SPRINT, 1.0)
	var fast: float = _flat(tac)
	check(tac.tac_left > 0.0 and absf(fast - plain * tac.TAC_SPEED) < 0.15, "tactical sprint: %.2f m/s against %.2f" % [fast, plain])
	var snap: Array = tac.snapshot()
	var tac_copy := await _player(Vector3(-85, 0.1, 40))
	tac_copy.set_state(snap)
	check(absf(tac_copy.tac_left - tac.tac_left) < 0.001 and tac_copy.tac_rest == tac.tac_rest, "a snapshot carries it (%.2f s left)" % tac_copy.tac_left)
	_hold(tac, Vector2(0, -1), NetInput.SPRINT | NetInput.TAC_SPRINT, tac.TAC_TIME)
	check(tac.tac_left == 0.0 and tac.tac_rest > 0.0 and absf(_flat(tac) - plain) < 0.15, "after %.0f s back to a sprint (%.2f m/s), resting %.1f s" % [tac.TAC_TIME, _flat(tac), tac.tac_rest])
	_hold(tac, Vector2(0, -1), NetInput.SPRINT | NetInput.TAC_SPRINT, 1.0)
	check(tac.tac_left == 0.0, "not again while resting")
	_hold(tac, Vector2.ZERO, 0, tac.TAC_REST)
	_hold(tac, Vector2(0, -1), NetInput.SPRINT | NetInput.TAC_SPRINT, 0.5)
	check(tac.tac_left > 0.0, "rested, again")
	_hold(tac, Vector2(0, -1), 0, 0.1)
	check(tac.tac_left == 0.0 and tac.tac_rest > 0.0, "stopping the sprint cuts it short, and it rests")

	# Breath (BalanceConfig.fight_stamina): a sprint spends it; run dry, the sprint is gone (a jog)
	# until it is back to fight_stamina_back; the aim shakes below fight_stamina_shaky; a snapshot
	# carries it; standing, it comes back after the pause.
	var runner := await _player(Vector3(-80, 0.1, 60))
	_hold(runner, Vector2(0, -1), NetInput.SPRINT, 2.0)
	check(runner.stamina < cfg.fight_stamina - 3.0 and runner.stamina > cfg.fight_stamina - 8.0 and not runner.winded, "2 s of sprint spends a little breath (%.0f left)" % runner.stamina)
	# (A sprint now lasts some 40 s: worked out from the 2 s spent, and the rest run down from a
	# little left, the floor here being shorter than 40 s of sprint.)
	var lasts: float = cfg.fight_stamina / maxf((cfg.fight_stamina - runner.stamina) / 2.0, 0.01)
	check(lasts > 30.0, "a sprint on the flat lasts over 30 s (%.0f s)" % lasts)
	runner.stamina = 6.0
	var waited := 0.0
	while not runner.winded and waited < 10.0:
		_hold(runner, Vector2(0, -1), NetInput.SPRINT, 0.25)
		waited += 0.25
	_hold(runner, Vector2(0, -1), NetInput.SPRINT, 0.5)
	var jog: float = _flat(runner)
	check(runner.winded and runner.stamina < cfg.fight_stamina_back and absf(jog - cfg.run_speed) < 0.3, "run dry: winded, a jog for all the sprint key (%.1f m/s)" % jog)
	check(runner.loadout.aim_factor > 1.0, "out of breath, the aim shakes (x%.2f)" % runner.loadout.aim_factor)
	var breath_copy := await _player(Vector3(-85, 0.1, 60))
	breath_copy.set_state(runner.snapshot())
	check(breath_copy.winded and absf(breath_copy.stamina - runner.stamina) < 0.01, "a snapshot carries the breath")
	_hold(runner, Vector2.ZERO, 0, 4.0)
	check(not runner.winded or runner.stamina >= cfg.fight_stamina_back - 1.0, "standing 4 s: breath back (%.0f)" % runner.stamina)
	_hold(runner, Vector2(0, -1), NetInput.SPRINT, 0.5)
	check(_flat(runner) > cfg.run_speed + 0.5, "and the sprint with it (%.1f m/s)" % _flat(runner))

	# A corner (Call of Duty's and PUBG's lean): a 3 m wall just in front of a bot, to its left as
	# it faces an enemy 20 m off. Standing there hides it, leaning right shows the enemy: a corner,
	# leaning right. Open ground is no cover; the middle behind the wall hides even leaning: none.
	# In a fight at that corner, the bot leans out right to shoot.
	var corner_bot := await _player(Vector3(-85, 0.1, 60))
	var corner_foe := await _player(Vector3(-85, 0.1, 40))
	_box(Vector3(-85.6, 1.5, 58.5), Vector3(1.4, 3.0, 0.4))
	await physics_frame
	var cb: RefCounted = load("res://scenes/range/bot_brain.gd").new(corner_bot, 11)
	var cb_space: PhysicsDirectSpaceState3D = corner_bot.get_world_3d().direct_space_state
	var cb_clear := func(from: Vector3, to: Vector3) -> bool:
		return cb_space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()
	cb._clear = cb_clear
	cb.last_known = corner_foe.global_position
	check(cb._cover_kind(corner_bot.global_position) == 1, "a wall's edge is a corner, leaning right (%d)" % cb._cover_kind(corner_bot.global_position))
	check(cb._cover_kind(Vector3(-80, 0.1, 60)) == 0, "open ground is no cover")
	check(cb._cover_kind(Vector3(-85.6, 0.1, 60)) == 0, "the middle behind the wall hides even leaning: no use")
	cb.state = 2
	cb.target = corner_foe
	cb._cover = corner_bot.global_position
	cb._cover_lean = 1
	cb._cover_check = 100.0
	var leaned := 0.0
	for i in int(round(4.0 / DT)):
		var f: NetInput = cb.think(DT, [corner_foe], cb_clear, PackedVector3Array(), Callable())
		f.buttons &= ~NetInput.FIRE
		corner_bot.simulate(f, DT)
		corner_foe.hp = corner_foe.MAX_HP
		leaned = maxf(leaned, corner_bot.lean)
	check(leaned > 0.8, "fighting at that corner the bot leans out right to shoot (lean %.2f)" % leaned)

	# A bot's attention: fighting A in front, it is shot by B from behind and turns to B (it kept on
	# A); shot by its own target, or by someone further than the A it can see, it stays on A.
	var bot := await _player(Vector3(-70, 0.1, -60))
	var foe_a := await _player(Vector3(-70, 0.1, -75))
	# (B and the far one kept out of the way until the fight with A is on: patrolling, the bot
	# takes the nearest it sees.)
	var foe_b := await _player(Vector3(-95, 0.1, 95))
	var foe_far := await _player(Vector3(-90, 0.1, 95))
	var brain: RefCounted = load("res://scenes/range/bot_brain.gd").new(bot, 7)
	var bot_space: PhysicsDirectSpaceState3D = bot.get_world_3d().direct_space_state
	var clear := func(from: Vector3, to: Vector3) -> bool:
		return bot_space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()
	var foes := [foe_a, foe_b, foe_far]
	var tick := func(seconds: float) -> void:
		for i in int(round(seconds / DT)):
			var f: NetInput = brain.think(DT, foes, clear, PackedVector3Array(), Callable())
			f.buttons &= ~NetInput.FIRE
			bot.simulate(f, DT)
	tick.call(1.5)
	check(brain.state == 2 and brain.target == foe_a, "fighting A, the one in front")
	foe_b.global_position = bot.global_position + Vector3(0, 0, 10)
	foe_far.global_position = bot.global_position + Vector3(0, 0, 40)
	await physics_frame
	brain.was_hit(foe_a.global_position, foe_a)
	check(brain.target == foe_a, "hit by A itself: still on A")
	brain.was_hit(foe_far.global_position, foe_far)
	check(brain.target == foe_a, "hit by one 40 m behind while A is seen 15 m off: still on A")
	brain.was_hit(foe_b.global_position, foe_b)
	tick.call(1.2)
	var to_b: Vector3 = foe_b.global_position - bot.global_position
	var off := absf(wrapf(brain._yaw - atan2(-to_b.x, -to_b.z), -PI, PI))
	check(brain.target == foe_b and off < 0.4, "hit by B 10 m behind: it turns to B (%.2f rad off it) and fights B" % off)
	_finish()


func _player(at: Vector3) -> Node:
	var p: Node = load("res://scenes/range/net_player.gd").new()
	p.setup(100 + _world.get_child_count(), BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	_world.add_child(p)
	p.global_position = at
	await physics_frame
	return p


## Runs `seconds` of identical input frames through the server simulation.
func _hold(p: Node, move: Vector2, buttons: int, seconds: float) -> void:
	for i in int(round(seconds / DT)):
		var f := NetInput.new()
		f.seq = i
		f.move = move
		f.buttons = buttons
		p.simulate(f, DT)


## As _hold, facing `yaw` (radians; 0 faces -Z).
func _hold_yaw(p: Node, move: Vector2, buttons: int, seconds: float, yaw: float) -> void:
	for i in maxi(int(round(seconds / DT)), 1):
		var f := NetInput.new()
		f.seq = i
		f.move = move
		f.yaw = yaw
		f.buttons = buttons
		p.simulate(f, DT)


func _flat(p: Node) -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()


func _box(centre: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = centre
	_world.add_child(body)
	return body


func check(cond: bool, msg: String) -> void:
	_checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	print("")
	print("%d checks, %d failed" % [_checks, _failures.size()])
	print("MOVEMENT TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
	quit(0 if _failures.is_empty() else 1)
