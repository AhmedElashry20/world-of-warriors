extends Node
## How well the bots get about a city (the owner, Dec 19: reviewing the GitHub library's
## navigation-mesh pattern against our street routes): a dedicated server with bots and no
## players near (--wow-bots-near: every bot as if a player stood by it), sampled every second:
##   godot --headless --path . -- --wow-server --wow-map=riyadh --wow-bots=30 --wow-bots-near --wow-bot-walk=120
## Per bot-second it counts the bot walking a route of its own (patrol or search, not a fight, not
## healing): moving on (over 0.5 m that second) or held up (under), the re-plans (BotBrain.replans:
## no ground gained for JAM_AFTER s) and the places they piled up, on a 10 m grid.

const SAMPLE := 1.0
const ROOF_STILL := 25
const IDLE_AFTER := 20.0
var _secs := 0.0


func _ready() -> void:
	_secs = float(GameState.cli.get("bot-walk", 120.0))
	_run.call_deferred()


## The nearest cover group and prop to `at` (what a bot standing 1 m up may be on).
func _near_props(r: Node, at: Vector3) -> String:
	var map: Node = r.get("map")
	if map == null or map.get("cover_spots") == null:
		return ""
	var p := Vector2(at.x, at.z)
	var best_cover := INF
	for c: Vector2 in map.cover_spots:
		best_cover = minf(best_cover, c.distance_to(p))
	var best_prop := INF
	for c: Array in map.clutter_spots:
		best_prop = minf(best_prop, (c[0] as Vector2).distance_to(p))
	var under := "?"
	var space := (r as Node3D).get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.5, 0), at - Vector3(0, 1.5, 0))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var c: Object = hit["collider"]
		under = "%s at y %.2f (%s, at %s, %s)" % [(c as Node).get_path() if c is Node else str(c), (hit["position"] as Vector3).y, c.get_class(), str((c as Node3D).global_position) if c is Node3D else "", str((c as Node).get_children().map(func(k: Node) -> String: return k.name + ":" + k.get_class())) if c is Node else ""]
	var ahead := ""
	return "cover %.1f m, prop %.1f m, under %s%s" % [best_cover, best_prop, under, ahead]


func _run() -> void:
	var r: Node = null
	while r == null or r.get("_bots") == null or (r.get("_bots") as Dictionary).is_empty():
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(10.0).timeout
	var last := {}
	var replans0 := {}
	for id: int in r._bots:
		replans0[id] = (r._bots[id] as BotBrain).replans
	var walking := 0
	var held := 0
	var fighting := 0
	var holds := {}
	var why := {}
	var t := 0.0
	# (On a roof, 4 m up or more, and not moving 1 m a second for ROOF_STILL s: a bot that cannot get
	# down; the playtest's battle royale had 14 to 18 such, Dec 19.)
	var roof_still := {}
	var roof_logged := {}
	# (On the ground, not fighting, and not 2 m from where it stood IDLE_AFTER s before: a bot
	# standing about; the QA pass's op matches counted 11 in Baghdad, Dec 20.)
	var idle_from := {}
	var idle_logged := {}
	while t < _secs:
		await get_tree().create_timer(SAMPLE).timeout
		t += SAMPLE
		for id: int in r._bots:
			var b: BotBrain = r._bots[id]
			if b.body == null or not b.body.alive:
				continue
			# (At a technical's gun, in its seat, by design: not lost.)
			if b.body.in_vehicle != 0:
				continue
			# (The caravan's guards keep by its camels, held up when it halts: not lost.)
			if r.get("_caravan_guards") != null and id in r._caravan_guards:
				continue
			var at: Vector3 = b.body.global_position
			if last.has(id) and not b.body.in_plane and not b.body.freefall and not b.body.chute:
				var moved := Vector2(at.x - last[id].x, at.z - last[id].z).length()
				if at.y > 4.0 and moved < 1.0:
					roof_still[id] = int(roof_still.get(id, 0)) + 1
					if roof_still[id] == ROOF_STILL and not roof_logged.has(id):
						roof_logged[id] = true
						print("ROOF bot %d still %d s at (%.1f, %.1f, %.1f) state %d, route %d, goal %s, fighting %s" % [id, ROOF_STILL, at.x, at.y, at.z, b.state,
							b._route.size(), str(b._route[-1]) if not b._route.is_empty() else "-", b.state == BotBrain.State.COMBAT])
				else:
					roof_still[id] = 0
				var anchor: Array = idle_from.get(id, [at, t])
				if b.state == BotBrain.State.COMBAT or b.target != null or b.body.knocked \
						or Vector2(at.x - (anchor[0] as Vector3).x, at.z - (anchor[0] as Vector3).z).length() > 2.0:
					idle_from[id] = [at, t]
				elif t - float(anchor[1]) >= IDLE_AFTER and not idle_logged.has(id):
					idle_logged[id] = true
					var bp: Node = b.body
					print("IDLE bot %d %.0f s at (%.1f, %.1f, %.1f) state %d, wait %.1f, route %d, goal %s, objective %s, unarmed %s, loot %s, hp %.0f, heal %s, hide %s, %s" % [id, t - float(anchor[1]), at.x, at.y, at.z, b.state,
						b._wait, b._route.size(), str(b._goal), str(b.objective), bp.loadout.primary_empty(), str(bp.get_meta("loot_near", PackedVector3Array())),
						bp.hp, bp.loadout.heal_left, str(b._hide_at), _near_props(r, at)])
				if b.state == BotBrain.State.COMBAT:
					fighting += 1
				elif not b._route.is_empty():
					walking += 1
					if moved < 0.5:
						held += 1
						var cell := Vector2i(floori(at.x / 10.0), floori(at.z / 10.0))
						holds[cell] = int(holds.get(cell, 0)) + 1
						if not why.has(cell):
							why[cell] = []
						if (why[cell] as Array).size() < 4:
							(why[cell] as Array).append("bot %d at (%.1f, %.1f, %.1f) state %d, %d points on, next %s, goal %s, jams %d, %s" % [id, at.x, at.y, at.z, b.state,
								b._route.size(), str(b._route[0]), str(b._route[-1]), b._jam_run, _near_props(r, at)])
			last[id] = at
	var replans := 0
	for id: int in r._bots:
		replans += (r._bots[id] as BotBrain).replans - int(replans0.get(id, 0))
	print("WALK %s: %d bots, %.0f s: %d bot-seconds on a route, %d held up (%.1f%%), %d fighting; %d re-plans (%.2f a bot-minute)" % [
		r.map_name, r._bots.size(), t, walking, held, 100.0 * held / maxf(walking, 1), fighting, replans, replans / maxf(r._bots.size() * t / 60.0, 0.001)])
	var cells := holds.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return int(holds[a]) > int(holds[b]))
	for c: Vector2i in cells.slice(0, 12):
		print("WALK held %d s at (%d, %d)" % [holds[c], c.x * 10 + 5, c.y * 10 + 5])
		for w: String in why.get(c, []):
			print("WALK   " + w)
	print("WALK DONE")
	get_tree().quit()
