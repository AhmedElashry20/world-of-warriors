extends Node
## Plays a story mission by itself, for a video of it (the owner judges by video):
##   godot --path . --resolution 1280x720 --write-movie <file.avi> --fixed-fps 30 -- --wow-host
##     --wow-map=riyadh --wow-time=sunset --wow-match=story --wow-story-auto --wow-story-play=300
## --wow-story-from=N starts at step N (0-based): the steps before it, a stealth one say, are skipped.
## The player is driven by the same BotBrain as the bots, sent to the step's place (fighting on
## the way, as a bot does for an objective). Prints each step as it starts; quits when the mission
## ends or after the given seconds.

var _seconds := 300.0
var _last_move := Vector2.ZERO
var _deaths := 0
var _was_alive := true
var _way: Array = []
var _slow := 0
var _aside := 0
var _side := 1.0


func _ready() -> void:
	_seconds = float(GameState.cli.get("story-play", "300"))
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("story") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var me: NetPlayer = r.local_player
	print("STORY places ", r.story.places, " checkpoint ", r.story.checkpoint, " me ", me.global_position)
	var brain := BotBrain.new(me, 777)
	var clear := func(from: Vector3, to: Vector3) -> bool:
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		return me.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	var city := r.map as CityMap
	# (The bots' ways, bent round what stands in them, where the range has them.)
	var way: Callable = Callable(r, "_bot_way") if r.has_method("_bot_way") else (Callable(city, "route") if city else Callable())
	r.input_source = func() -> NetInput:
		var m: StoryMission = r.story_view
		if m == null or m.state != StoryMission.State.PLAYING or r.story_target == Vector3.INF:
			var idle := NetInput.new()
			idle.yaw = me.yaw
			return idle
		# Far from where the step leads: straight there along the streets (a bot wanders after
		# sounds and lost the gate to hold); near it, the bot's fighting.
		var far: float = m.radius() * 0.7 if String(m.step().get("kind", "")) != "clear" else 30.0
		var holding := String(m.step().get("kind", "")) == "hold"
		if me.global_position.distance_to(r.story_target) > far and (holding or not (brain.target and brain.target.alive and brain._visible)):
			if _way.is_empty() or (_way.back() as Vector3).distance_to(r.story_target) > 2.0:
				# (In sight of it, straight there: the streets' way out of Masmak's yard led it round and round.)
				var seen: bool = clear.call(me.global_position + Vector3(0, 0.6, 0), r.story_target + Vector3(0, 0.6, 0))
				_way = (way.call(me.global_position, r.story_target) if city and not seen else []) + [r.story_target]
			# (At 0.8 m: passing a point at 2 m cut a Cairo lane's corner into a house and stuck.)
			while _way.size() > 1 and Vector2(me.global_position.x - (_way[0] as Vector3).x, me.global_position.z - (_way[0] as Vector3).z).length() < 0.8:
				_way.pop_front()
			var to: Vector3 = (_way[0] as Vector3) - me.global_position
			var go := NetInput.new()
			go.yaw = atan2(-to.x, -to.z)
			go.move = Vector2(0.0, -1.0)
			go.buttons = NetInput.SPRINT
			# Against something (a stall by the start): a sidestep round it, then the way afresh.
			_slow = _slow + 1 if Vector2(me.velocity.x, me.velocity.z).length() < 0.6 else 0
			if _slow > 40 and _aside == 0:
				_aside = 60
				_side = -_side
			if _aside > 0:
				_aside -= 1
				go.move = Vector2(_side, 0.35)
				if _aside == 0:
					_way = []
					_slow = 0
			brain._yaw = go.yaw
			_last_move = go.move
			return go
		_way = []
		# A charge to set: stand at it holding use.
		if String(m.step().get("kind", "")) == "plant" and me.global_position.distance_to(r.story_target) <= m.radius() - 0.5:
			var hold_use := NetInput.new()
			hold_use.yaw = me.yaw
			hold_use.buttons = NetInput.USE
			return hold_use
		brain.objective = r.story_target
		brain.objective_radius = 3.0
		brain.hurry = true
		var f: NetInput = brain.think(get_physics_process_delta_time(), r._bot_enemies(1), clear, PackedVector3Array([r.story_target]), way if city else Callable())
		_last_move = f.move
		return f
	var t := 0.0
	var last := -1
	while t < _seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
		var m: StoryMission = r.story_view
		if GameState.cli.has("story-from") and m and m.state == StoryMission.State.PLAYING:
			var from := int(GameState.cli["story-from"])
			GameState.cli.erase("story-from")
			for id: int in r.story.enemies.duplicate():
				r._remove_bot(id)
			r.story.enemies.clear()
			r.story.mission._enter(from)
			r.story._enter_step()
			me.global_position = r.story.checkpoint
		if not me.alive and _was_alive:
			_deaths += 1
		_was_alive = me.alive
		if int(t) % 10 == 0 and int(t) != int(t - get_process_delta_time()):
			print("  %.0f s: at %s, %.1f m to %s, state %s, brain %s route %d goal %s stuck %.1f enemies %d hp %.0f deaths %d way %s vel %s veh %s plane %s" % [t, me.global_position.snapped(Vector3.ONE * 0.1), me.global_position.distance_to(r.story_target), r.story_target.snapped(Vector3.ONE * 0.1), m.state if m else -1, brain.state, brain._route.size(), brain._goal.snapped(Vector3.ONE), brain._stuck, r.story.enemies.size(), me.hp, _deaths, _way.slice(0, 3), me.velocity.snapped(Vector3.ONE * 0.1), me.in_vehicle, me.in_plane])
		if m and int(t) % 10 == 0 and int(t) != int(t - get_process_delta_time()):
			var ds := []
			for fid: int in r.story.friends:
				var f: Node = r.players.get(fid)
				if f:
					ds.append(roundi(f.global_position.distance_to(me.global_position)))
			if m.step_time > 60.0 and not r.story.enemies.is_empty():
				print("STORY enemies at %s" % [r.story._alive_enemies().map(func(e: Node3D) -> Vector3: return e.global_position.snapped(Vector3.ONE * 0.1))])
			print("STORY friends at %s m from the player (step %s)" % [ds, m.step().get("kind", "")])
		if m and m.index != last:
			last = m.index
			print("STORY step %d (%s) at %.0f s" % [m.index, m.step().get("kind", ""), t])
		if m and m.state in [StoryMission.State.WON, StoryMission.State.FAILED]:
			print("STORY %s at %.0f s %s" % ["WON" if m.state == StoryMission.State.WON else "FAILED", t, m.fail_key])
			var hold := 0.0
			while hold < 5.0:
				await get_tree().process_frame
				hold += get_process_delta_time()
			var hud: StoryHud = r.find_children("*", "StoryHud", true, false).front() if not r.find_children("*", "StoryHud", true, false).is_empty() else null
			print("STORY end shown %s: %s" % [hud._end.visible if hud else false, hud._end_stats.text if hud else ""])
			# --wow-story-next: then Next mission, and wait for it to load.
			if hud and GameState.cli.has("story-next"):
				var was := m.id
				hud._play(hud._end_play)
				var w := 0.0
				var nr: Node = null
				while w < 90.0:
					await get_tree().process_frame
					w += get_process_delta_time()
					var cur := get_tree().current_scene
					if cur and cur != r and cur.has_method("ping_ms") and cur.get("story_view") != null:
						nr = cur
						break
				print("STORY next: from %s to %s on %s" % [was, nr.story_view.id if nr else "nothing", nr.map_name if nr else "-"])
			break
	print("STORY PLAY DONE")
	get_tree().quit()
