extends SceneTree
## What COUNT walking soldiers cost a frame, drawn: the same scene, a camera on them, variants taken
## in turn ROUNDS times in one run (so a busy machine weighs on each alike). Prints each variant's
## mean frame time (wall clock; 60 soldiers, as fewer stay under the screen's 144 Hz cap). This Mac
## swings by 2x between rounds: read the means over several runs, not one round.
##   godot --path . --resolution 1280x720 --disable-vsync --max-fps 0 --script res://tools/soldier_cost.gd
## Variants: "one skin" (as in the game), "own skins" (NIMR's 23 parts on their file's 11 Skins).

const COUNT := 60
const FRAMES := 300
const ROUNDS := 4


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(6, 3, 16)
	cam.look_at(Vector3(6, 1, 4))
	var variants := ["one skin", "own skins"]
	var wall := {}
	for v: String in variants:
		wall[v] = 0.0
	for round in ROUNDS:
		for v: String in variants:
			NimrModel.own_skins = v == "own skins"
			var models: Array[SoldierModel] = []
			for i in COUNT:
				var m := SoldierModel.new()
				world.add_child(m)
				m.position = Vector3((i % 10) * 1.5 - 1.0, 0.0, (i / 10) * 2.5 - 2.0)
				models.append(m)
			for f in 60:
				await process_frame
			var t0 := Time.get_ticks_usec()
			for f in FRAMES:
				for m in models:
					m.animate(3.0, 0.0, 0.0)
				await process_frame
			var ms := (Time.get_ticks_usec() - t0) / 1000.0 / FRAMES
			wall[v] = float(wall[v]) + ms
			print("SOLDIERS round %d, %s: frame %.2f ms" % [round + 1, v, ms])
			for m in models:
				m.queue_free()
			await process_frame
	for v: String in variants:
		print("SOLDIERS mean, %s: frame %.2f ms (%d soldiers)" % [v, float(wall[v]) / ROUNDS, COUNT])
	quit()
