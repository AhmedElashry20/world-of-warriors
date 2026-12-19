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
var _secs := 0.0


func _ready() -> void:
	_secs = float(GameState.cli.get("bot-walk", 120.0))
	_run.call_deferred()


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
	while t < _secs:
		await get_tree().create_timer(SAMPLE).timeout
		t += SAMPLE
		for id: int in r._bots:
			var b: BotBrain = r._bots[id]
			if b.body == null or not b.body.alive:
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
							(why[cell] as Array).append("bot %d at (%.1f, %.1f, %.1f) state %d, %d points on, next %s, goal %s, jams %d" % [id, at.x, at.y, at.z, b.state,
								b._route.size(), str(b._route[0]), str(b._route[-1]), b._jam_run])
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
