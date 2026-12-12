extends SceneTree
## What the soldiers' animation costs a frame (the trees' advance, where the clips are blended and
## put on the skeletons), with the tactical clips and without them (the old walks), for 20 armed
## soldiers walking, jogging and running every way, 4 to 80 m from the eye (the far ones advance every
## other frame: SoldierModel.ANIM_HALF_FROM, the farther ones less: anim_every); 4 to 194 m (a match:
## most bodies far); and all 20 near, every frame:
##   godot --headless --path . --script res://tools/animation/gait_cost.gd

const COUNT := 20
const FRAMES := 600


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	for spread: float in [4.0, 10.0, 0.0]:
		for on: bool in [false, true]:
			await _measure(on, spread)
	quit()


func _measure(on: bool, spread: float) -> void:
	var bodies: Array[SoldierModel] = []
	for i in COUNT:
		var s := SoldierModel.new()
		s.tactical_on = on
		s.position = Vector3(0.0, 0.0, -(4.0 + i * spread))
		root.add_child(s)
		bodies.append(s)
	await process_frame
	var dt := 1.0 / 60.0
	SoldierModel.anim_usec = 0
	RigCopy.spent_usec = 0
	RigCopy.copies = 0
	for f in FRAMES:
		for i in COUNT:
			var s := bodies[i]
			# Each its own speed and way, changing over time.
			var t := f * dt + i * 0.7
			var speed := 1.9 + 1.7 * sin(t * 0.5)
			var off := wrapf(t * 0.8, -PI, PI)
			var st := s.legs_for(off, speed)
			s.backward = bool(st["backward"])
			s.move_off = off - float(st["turn"])
			s.animate(speed, 0.0, 0.0, 0.0, 1.0 if i % 2 == 0 else 0.0)
		await process_frame
	print("GAIT COST %s, %s: %.3f ms a frame for %d soldiers (%.1f us each)" % ["tactical" if on else "old walks",
		"4 to %.0f m away" % (4.0 + (COUNT - 1) * spread) if spread > 0.0 else "all 4 m away", SoldierModel.anim_usec / 1000.0 / FRAMES, COUNT,
		float(SoldierModel.anim_usec) / FRAMES / COUNT])
	print("  copied to the drawn bodies: %.3f ms a frame (%d copies)" % [RigCopy.spent_usec / 1000.0 / FRAMES, RigCopy.copies])
	for s in bodies:
		s.queue_free()
	await process_frame
