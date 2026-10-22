extends TestCase
## Sounds: RangeFx finds the recorded gunshots and footsteps the way an exported game does (the
## folder may list only ".import" files), and every sound it picks for a shot or a step exists.


func test_recorded_sounds_load() -> void:
	var sounds := RangeFx.load_sounds()
	for name in ["rifle_close", "rifle_far", "pistol_close", "pistol_far", "footstep_concrete_000", "footstep_snow_004", "crack_1", "mag_in"]:
		check(sounds.get(name) is AudioStream, "%s is loaded" % name)
	check(not sounds.has("rifle_shot_1") and not sounds.has("step_sand_1"), "the synthesised gunshots and steps are gone")


func test_every_chosen_sound_exists() -> void:
	var sounds := RangeFx.load_sounds()
	check_eq(RangeFx.gunshot_sound("rifle", 0.0), "rifle_close", "our own shot is the close take")
	check_eq(RangeFx.gunshot_sound("rifle", RangeFx.FAR_SHOT + 10.0), "rifle_far", "a far shot is the far take")
	for kind in ["rifle", "pistol"]:
		for d in [0.0, 200.0]:
			check(sounds.has(RangeFx.gunshot_sound(kind, d)), "%s at %.0f m has a recording" % [kind, d])
	for i in 20:
		for hard in [false, true]:
			var name := RangeFx.step_sound(hard)
			check(sounds.has(name) and name.begins_with("footstep_concrete_" if hard else "footstep_snow_"), "step %s exists" % name)
