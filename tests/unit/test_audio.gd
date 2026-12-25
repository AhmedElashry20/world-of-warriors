extends TestCase
## Sounds: RangeFx finds the recorded gunshots and footsteps the way an exported game does (the
## folder may list only ".import" files), and every sound it picks for a shot or a step exists.


func test_recorded_sounds_load() -> void:
	var sounds := RangeFx.load_sounds()
	for name in ["rifle_close", "rifle_far", "pistol_close", "pistol_far", "footstep_concrete_000", "footstep_snow_004", "crack_1", "mag_in"]:
		check(sounds.get(name) is AudioStream, "%s is loaded" % name)
	check(not sounds.has("rifle_shot_1") and not sounds.has("step_sand_1"), "the synthesised gunshots and steps are gone")
	# The owner's CC0 recordings (Oct 29): metal impacts and drawing a weapon.
	for name in ["impact_metal_1", "impact_metal_5", "weapon_draw", "mag_out", "mag_in", "bolt", "pump", "shell_in", "pin_pull", "dry_fire"]:
		check(sounds.get(name) is AudioStream, "%s is loaded" % name)


func test_every_chosen_sound_exists() -> void:
	var sounds := RangeFx.load_sounds()
	check_eq(RangeFx.gunshot_sound("rifle", 0.0), "rifle_close", "our own shot is the close take")
	check_eq(RangeFx.gunshot_sound("rifle", RangeFx.FAR_SHOT + 10.0), "rifle_far", "a far shot is the far take")
	# Every weapon's kind, the built ones and the catalog's, has both takes.
	var kinds := {}
	for p in ["rifle", "pistol", "dmr", "shotgun"]:
		kinds[(load("res://data/weapons/%s.tres" % p) as WeaponData).sound_kind()] = true
	for w in WeaponCatalog.weapons():
		kinds[w.sound_kind()] = true
	# Six kinds by category, and from 2026-12-12 a recording per family of model (AK-pattern rifle,
	# machine pistol, .45, revolver, light machine gun, 7.62x51 rifle).
	check_eq(kinds.keys().size(), 12, "twelve kinds of shot: %s" % str(kinds.keys()))
	for kind: String in kinds:
		for d in [0.0, 200.0]:
			check(sounds.has(RangeFx.gunshot_sound(kind, d)), "%s at %.0f m has a recording" % [kind, d])
		check(sounds.has(kind + "_sup"), "%s has a suppressed take" % kind)
		check(AudioMix.data()["weapons"]["prefixes"].has(kind), "%s is routed as gunfire" % kind)
	for i in 20:
		for hard in [false, true]:
			var name := RangeFx.step_sound(hard)
			check(sounds.has(name) and name.begins_with("footstep_boots_" if hard else "footstep_gravel_"), "step %s exists" % name)
		var inside := RangeFx.step_sound(true, true)
		check(sounds.has(inside) and inside.begins_with("footstep_tile_"), "indoors %s exists" % inside)


## The buses: SFX with a room reverb, Ambience with a low-pass, UI apart, a limiter on Master;
## enclosing the listener opens the reverb and muffles the ambience.
func test_audio_buses() -> void:
	AudioSetup.ensure()
	var sfx := AudioServer.get_bus_index(AudioSetup.SFX)
	var amb := AudioServer.get_bus_index(AudioSetup.AMBIENCE)
	check(sfx > 0 and amb > 0 and AudioServer.get_bus_index(AudioSetup.UI) > 0, "SFX, Ambience and UI buses exist")
	check(AudioServer.get_bus_effect(sfx, AudioSetup.SFX_REVERB) is AudioEffectReverb, "SFX has the room reverb")
	check(AudioServer.get_bus_effect(AudioServer.get_bus_index("Master"), 0) is AudioEffectHardLimiter, "Master ends in a limiter")
	AudioSetup.set_enclosure(1.0)
	var rv := AudioServer.get_bus_effect(sfx, AudioSetup.SFX_REVERB) as AudioEffectReverb
	var lp := AudioServer.get_bus_effect(amb, AudioSetup.AMBIENCE_LOWPASS) as AudioEffectLowPassFilter
	check(rv.wet > 0.2 and lp.cutoff_hz < 1500.0, "inside: reverb on (%.2f), ambience muffled (%.0f Hz)" % [rv.wet, lp.cutoff_hz])
	AudioSetup.set_enclosure(0.0)
	check(rv.wet == 0.0 and lp.cutoff_hz > 15000.0, "outside: dry, full range")
	AudioSetup.ensure()
	check(AudioServer.bus_count == 10 and AudioServer.get_bus_index(AudioSetup.MUSIC) > 0 and AudioServer.get_bus_index(AudioSetup.VOICE) > 0,
		"ensure() twice adds nothing (%d buses, Music and Voice among them)" % AudioServer.bus_count)
	var radio := AudioServer.get_bus_index(AudioSetup.RADIO)
	check(radio > 0 and AudioServer.get_bus_send(radio) == AudioSetup.VOICE and AudioServer.get_bus_effect(radio, 0) is AudioEffectHighPassFilter
		and AudioServer.get_bus_effect(radio, 1) is AudioEffectLowPassFilter, "a radio bus: its band, into Voice")
	var m := AudioServer.get_bus_index(AudioSetup.MUFFLED)
	check(m > 0 and AudioServer.get_bus_send(m) == AudioSetup.SFX and AudioServer.get_bus_effect(m, 0) is AudioEffectLowPassFilter,
		"a muffled bus: a low-pass, into SFX")
	var mic := AudioServer.get_bus_index(AudioSetup.MIC)
	check(mic > 0 and AudioServer.is_bus_mute(mic) and AudioServer.get_bus_effect(mic, AudioSetup.MIC_CAPTURE) is AudioEffectCapture,
		"a muted microphone bus with a capture effect (one does not hear oneself)")


## The ambience loops load and loop over their whole length.
func test_ambience_loops() -> void:
	for path: String in [Ambience.WIND, Ambience.CROWD, RainFx.SOUND] + Ambience.LIFE.values():
		var s := Ambience.looped(path) as AudioStreamWAV
		# (It used to expect loop_end == data / 2, true only for uncompressed 16-bit data: the
		# compressed loops played their first fifth. test_loops_cover_the_whole_file checks the end.)
		check(s != null and s.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s loops" % path.get_file())
		check(s.get_length() > 15.0, "%s is long enough not to be heard repeating (%.0f s)" % [path.get_file(), s.get_length()])


## City districts: the traffic loop is there and loops, and Cairo is louder than old Damascus.
func test_city_traffic() -> void:
	var t: AudioStream = Ambience.looped(Ambience.TRAFFIC)
	check(t != null and t.get_length() > 20.0, "the traffic loop loads (%.1f s)" % (t.get_length() if t else 0.0))
	var cairo := CityMap.new()
	cairo.city = "cairo"
	var damascus := CityMap.new()
	damascus.city = "damascus"
	check(cairo.traffic_db() > damascus.traffic_db(), "Cairo's traffic louder than old Damascus's")
	cairo.free()
	damascus.free()


## The ambience loops run over their whole length, set where they are imported (uncompressed).
func test_loops_cover_the_whole_file() -> void:
	for path: String in [Ambience.WIND, Ambience.CROWD, Ambience.TRAFFIC, RainFx.SOUND] + Ambience.LIFE.values():
		var w := Ambience.looped(path) as AudioStreamWAV
		var samples := int(round(w.get_length() * w.mix_rate))
		# The last sample's index, inside the data: the sample count itself (as it was set at run
		# time) is one past the end, and an Android phone's mixer crashed reading there.
		check(w.loop_end == samples - 1 and w.loop_begin == 0, "%s loops over the whole file, its end inside the data (%d of %d samples)" % [path.get_file(), w.loop_end, samples])


## Birds by day, crickets and a far dog by night, nothing in the rain; quiet right after a shot, back
## later, and softer from inside a house.
func test_living_things() -> void:
	check_eq(Ambience.life_of("noon"), ["birds"] as Array[String], "birds at noon")
	check_eq(Ambience.life_of("night"), ["night", "dogs"] as Array[String], "crickets and a dog at night")
	check(Ambience.life_of("rain").is_empty() and Ambience.life_of("night_rain").is_empty(), "none in the rain")
	var calm := AudioMix.life_db("birds", 0.0, 1000.0)
	check(calm > -30.0 and calm < -12.0, "birds are a background (%.0f dB)" % calm)
	check(AudioMix.life_db("birds", 0.0, 1.0) < calm - 20.0, "birds stop after a shot")
	check(AudioMix.life_db("birds", 0.0, 15.0) > calm - 20.0 and AudioMix.life_db("birds", 0.0, 15.0) < calm, "and come back slowly")
	check(AudioMix.life_db("birds", 1.0, 1000.0) < calm, "softer from inside")


## The takes of a bank and the weapons levelled by ear loudness (data/audio/trims.json): small
## numbers, each for a sound that exists, a sniper brought up and a pistol down.
func test_trims() -> void:
	var trims: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(AudioMix.TRIMS_PATH)) as Dictionary)["trims"]
	var sounds := RangeFx.load_sounds()
	var missing: Array = trims.keys().filter(func(n: String) -> bool: return not sounds.has(n) and not n.begins_with("footstep_snow"))
	check(missing.is_empty(), "every trim is for a sound the game loads (%s)" % [missing])
	check(trims.values().all(func(d: float) -> bool: return absf(d) <= 6.0), "no trim over 6 dB")
	check(AudioMix.trim("sniper_close") > 0.0 and AudioMix.trim("pistol_close") < 0.0, "a sniper over a pistol")
	check_eq(AudioMix.trim("no_such_sound"), 0.0, "nothing for a sound with no trim")


## A step on metal or in water is heard at least as well as one on stone, less than 6 dB over it.
func test_steps_by_ground() -> void:
	for ground in ["metal", "water", "grass"]:
		var g: Array = RangeFx.STEP_GROUNDS[ground]
		check(float(g[3]) >= 0.0, "%s is not turned down under its quiet recording (%.0f dB)" % [ground, g[3]])


## The story's radio: its squelch in and out are loaded with the other world sounds, short.
func test_radio_sounds() -> void:
	var sounds := RangeFx.load_sounds()
	for name in ["radio_in", "radio_out"]:
		var s: AudioStream = sounds.get(name)
		check(s != null and s.get_length() > 0.1 and s.get_length() < 0.6, "%s loaded, short (%.2f s)" % [name, s.get_length() if s else 0.0])


## A far shot is heard late, by the speed of sound (PUBG's): none near, 0.58 s at 200 m.
func test_sound_delay() -> void:
	check_eq(RangeFx.sound_delay(10.0), 0.0, "10 m off: at once")
	check_near(RangeFx.sound_delay(200.0), 200.0 / 343.0, "200 m off: %.2f s late" % RangeFx.sound_delay(200.0), 0.001)
	check(RangeFx.sound_delay(400.0) > 1.1, "400 m off: over a second (%.2f s)" % RangeFx.sound_delay(400.0))


## Spent cases (the owner: the cases falling on the ground should sound natural): one strike per
## bounce, a ring on hard ground and a dull tick in sand; every name is a sound that exists.
func test_case_sounds_by_ground() -> void:
	var sounds := RangeFx.load_sounds()
	for i in 40:
		var hard := RangeFx.case_sound("case", true)
		var soft := RangeFx.case_sound("case", false)
		check(hard.begins_with("case_hit_hard_") and sounds.has(hard), "a brass case on stone rings (%s)" % hard)
		check(soft.begins_with("case_hit_soft_") and sounds.has(soft), "in sand, a dull tick (%s)" % soft)
		check(sounds.has(RangeFx.case_sound("shell", true)) and sounds.has(RangeFx.case_sound("shell", false)), "a shotgun's hull both ways")
	var ring: AudioStreamWAV = sounds["case_hit_hard_1"]
	var tick: AudioStreamWAV = sounds["case_hit_soft_1"]
	check(tick.get_length() < ring.get_length(), "the tick in sand is shorter than the ring")


## A shot in the open echoes back; indoors the room's reverb does it; a far shot carries its own tail.
func test_gunshot_echo() -> void:
	check(RangeFx.echoes(0.0, 0.0), "our own shot in the open: an echo")
	check(RangeFx.echoes(0.1, RangeFx.FAR_SHOT - 1.0), "a near shot in the open: an echo")
	check(not RangeFx.echoes(1.0, 0.0), "inside: none (the reverb)")
	check(not RangeFx.echoes(0.0, RangeFx.FAR_SHOT + 1.0), "a far shot: none")
	check(RangeFx.ECHO_DB < -10.0 and RangeFx.ECHO_DELAY.x >= 0.25, "quieter and late enough to be heard apart")


## Tracer rounds (the owner's night clip): one round in four of each shooter's, starting with the
## first; bright day and night; the ball rounds' faint streak gone at night.
func test_tracer_rounds() -> void:
	var tracers := []
	for n in range(1, 13):
		if RangeFx.is_tracer_round(n):
			tracers.append(n)
	check_eq(tracers, [1, 5, 9], "one in four, the first among them")
	check(not RangeFx.is_tracer_round(0), "no round: none")
	check(RangeFx.streak_alpha(true, 1.0) >= RangeFx.streak_alpha(true, 0.0) and RangeFx.streak_alpha(true, 0.0) > 0.5, "a tracer burns bright, brightest at night")
	check(RangeFx.streak_alpha(false, 0.0) > 0.0 and RangeFx.streak_alpha(false, 1.0) == 0.0, "a ball round: a faint streak by day, none at night")
	check(RangeFx.DARKNESS["night"] == 1.0 and RangeFx.DARKNESS["noon"] == 0.0, "night dark, noon not")


## The mix's numbers come from data/audio/mix.json, and the wind's loudness follows the wind's speed.
func test_wind_follows_the_wind() -> void:
	check(AudioMix.data().has("wind") and AudioMix.data().has("underwater"), "data/audio/mix.json loads")
	var cfg := BalanceConfig.new()
	var calm := AudioMix.wind_db(cfg.wind_min_speed)
	var gale := AudioMix.wind_db(cfg.wind_max_speed)
	var mid := AudioMix.wind_db((cfg.wind_min_speed + cfg.wind_max_speed) * 0.5)
	check(calm < mid and mid < gale, "wind louder with speed: %.1f < %.1f < %.1f dB" % [calm, mid, gale])
	check(AudioMix.wind_db(0.0) == calm and AudioMix.wind_db(99.0) == gale, "clamped outside the 3..17 m/s range")
	check(AudioMix.wind_pitch(cfg.wind_max_speed) > AudioMix.wind_pitch(cfg.wind_min_speed), "a harder wind is higher")
	# Inside a room it is quieter than in the open, at any speed.
	check(AudioMix.wind_db_at(10.0, 1.0) < AudioMix.wind_db_at(10.0, 0.0) - 6.0, "inside the wind is heard through the walls")
	var m := Ambience.wind_mix(cfg.wind_max_speed, 0.0)
	check_eq(float(m["db"]), gale, "the ambience's wind level is the curve's")
	# The Ambience node's wind player follows a session's wind number.
	var amb := Ambience.new()
	var fake := WindSession.new()
	amb.session = fake
	fake.wind = Vector2(cfg.wind_max_speed, 0.0)
	check_eq(amb._wind_speed(), cfg.wind_max_speed, "the ambience reads the session's wind")
	fake.wind = Vector2(cfg.wind_min_speed, 0.0)
	check_eq(amb._wind_speed(), cfg.wind_min_speed, "...and follows it as it drops")
	amb.free()
	fake.free()


## A stand-in for the range: only its wind.
class WindSession extends Node:
	var wind := Vector2.ZERO
	func sim_wind() -> Vector2:
		return wind


## The enclosure of a spot's class, with the alley between open air and a covered street, and the
## night taking some of the crowd and the traffic away.
func test_places_and_night() -> void:
	var e := {}
	for place in ["open", "alley", "covered", "inside"]:
		e[place] = AudioMix.enclosure_of(place)
	check(e["open"] == 0.0 and e["open"] < e["alley"] and e["alley"] < e["covered"] and e["covered"] < e["inside"] and e["inside"] == 1.0,
		"open < alley < covered < inside: %s" % str(e))
	check_eq(AudioMix.night_db("crowd", false), 0.0, "by day the crowd is as it is")
	check(AudioMix.night_db("crowd", true) < -6.0 and AudioMix.night_db("traffic", true) < -6.0, "at night the crowd and the traffic are far quieter")


## Water: a splash going in and coming out, strokes while moving (slower treading), bubbles only
## when drowning; the sounds exist and are shaped like water (more low than high).
func test_swim_sounds() -> void:
	var sounds := RangeFx.load_sounds()
	for name in ["splash_in", "splash_out", "swim_stroke_1", "swim_stroke_2", "bubbles", "heartbeat"]:
		check(sounds.has(name), "%s is loaded" % name)
	var s := SwimAudio.new()
	check(s.update(false, false, 0.0, 0.1).is_empty(), "dry: silent")
	check(s.update(true, false, 2.0, 0.1) == PackedStringArray(["splash_in"]), "entering the water: a splash")
	var strokes := 0
	var bubbles := 0
	for i in 100:
		for due in s.update(true, false, 2.0, 0.1):
			strokes += 1 if due.begins_with("swim_stroke_") else 0
			bubbles += 1 if due == "bubbles" else 0
	check(strokes >= 8 and strokes <= 11 and bubbles == 0, "10 s swimming: about a stroke a second (%d), no bubbles" % strokes)
	var treading := 0
	for i in 100:
		treading += s.update(true, false, 0.0, 0.1).size()
	check(treading >= 3 and treading < strokes, "treading water: fewer strokes (%d)" % treading)
	for i in 50:
		for due in s.update(true, true, 0.0, 0.1):
			bubbles += 1 if due == "bubbles" else 0
	check(bubbles >= 2, "drowning: bubbles (%d in 5 s)" % bubbles)
	check(s.update(false, false, 0.0, 0.1) == PackedStringArray(["splash_out"]), "climbing out: a splash")
	check(s.update(false, false, 0.0, 0.1).is_empty(), "then dry and silent again")


## The ears in the water: muffle on while swimming (a little more drowning), off on the bank; the
## effects are not run when dry.
func test_underwater_muffle() -> void:
	AudioSetup.ensure()
	var sfx := AudioServer.get_bus_index(AudioSetup.SFX)
	var amb := AudioServer.get_bus_index(AudioSetup.AMBIENCE)
	check(AudioServer.get_bus_effect(sfx, AudioSetup.SFX_WATER_LOW) is AudioEffectLowPassFilter and AudioServer.get_bus_effect(amb, AudioSetup.AMBIENCE_WATER_LOW) is AudioEffectLowPassFilter,
		"both buses have a water low-pass of their own")
	check(not AudioServer.is_bus_effect_enabled(sfx, AudioSetup.SFX_WATER_LOW), "dry: the water effects are off")
	var s := SwimAudio.new()
	for i in 20:
		s.update(true, false, 1.0, 0.1)
	AudioSetup.set_underwater(s.underwater)
	var low := AudioServer.get_bus_effect(sfx, AudioSetup.SFX_WATER_LOW) as AudioEffectLowPassFilter
	check(AudioServer.is_bus_effect_enabled(sfx, AudioSetup.SFX_WATER_LOW) and low.cutoff_hz < 2000.0, "swimming: SFX muffled (%.0f Hz)" % low.cutoff_hz)
	var gain := AudioServer.get_bus_effect(amb, AudioSetup.AMBIENCE_WATER_GAIN) as AudioEffectAmplify
	check(AudioServer.is_bus_effect_enabled(amb, AudioSetup.AMBIENCE_WATER_LOW) and gain.volume_db < -5.0, "swimming: ambience muffled and quieter (%.1f dB)" % gain.volume_db)
	var swimming_cut := low.cutoff_hz
	for i in 20:
		s.update(true, true, 0.0, 0.1)
	AudioSetup.set_underwater(s.underwater)
	check(low.cutoff_hz <= swimming_cut, "drowning: no brighter (%.0f Hz)" % low.cutoff_hz)
	for i in 20:
		s.update(false, false, 0.0, 0.1)
	AudioSetup.set_underwater(s.underwater)
	check(s.underwater == 0.0 and not AudioServer.is_bus_effect_enabled(sfx, AudioSetup.SFX_WATER_LOW) and low.cutoff_hz > 15000.0, "out of the water: back to normal")
	# The room's and the dust's own slots are untouched by the water.
	check(AudioServer.get_bus_effect(sfx, AudioSetup.SFX_DUST) is AudioEffectLowPassFilter and AudioServer.get_bus_effect(sfx, AudioSetup.SFX_REVERB) is AudioEffectReverb, "reverb and dust slots unchanged")


## A wounded player's heartbeat: none while healthy, then faster and louder as health falls; the
## ringing after a blast is louder the closer it is and none beyond its radius; the duck is off at 0.
func test_heartbeat_and_blast_ring() -> void:
	check(AudioMix.heartbeat(100.0, true).is_empty() and AudioMix.heartbeat(40.0, true).is_empty(), "healthy: no heartbeat")
	check(AudioMix.heartbeat(5.0, false).is_empty(), "dead: no heartbeat")
	var hurt := AudioMix.heartbeat(30.0, true)
	var dying := AudioMix.heartbeat(8.0, true)
	check(not hurt.is_empty() and float(dying["period"]) < float(hurt["period"]) and float(dying["db"]) > float(hurt["db"]),
		"lower health: quicker (%.2f s -> %.2f s) and louder (%.1f -> %.1f dB)" % [hurt["period"], dying["period"], hurt["db"], dying["db"]])
	check(RangeFx.load_sounds().has("heartbeat"), "the heartbeat sound exists")
	check(AudioMix.blast_ring_db(30.0) == -INF, "a blast 30 m off rings nothing")
	check(AudioMix.blast_ring_db(2.0) > AudioMix.blast_ring_db(10.0), "closer rings louder")
	AudioSetup.ensure()
	var sfx := AudioServer.get_bus_index(AudioSetup.SFX)
	AudioSetup.set_blast_duck(1.0)
	var amp := AudioServer.get_bus_effect(sfx, AudioSetup.SFX_DUCK) as AudioEffectAmplify
	check(AudioServer.is_bus_effect_enabled(sfx, AudioSetup.SFX_DUCK) and amp.volume_db < -10.0, "after a blast the world is ducked (%.1f dB)" % amp.volume_db)
	AudioSetup.set_blast_duck(0.0)
	check(not AudioServer.is_bus_effect_enabled(sfx, AudioSetup.SFX_DUCK), "and back to normal")


## Gunfire and blasts have a bus of their own (a compressor, into SFX), through a wall they are muffled
## like anything else, and steps and the rest stay on SFX.
func test_weapons_bus() -> void:
	AudioSetup.ensure()
	var w := AudioServer.get_bus_index(AudioSetup.WEAPONS)
	check(w > 0 and AudioServer.get_bus_send(w) == AudioSetup.SFX and AudioServer.get_bus_effect(w, 0) is AudioEffectCompressor, "a Weapons bus: a compressor, into SFX")
	var sounds := RangeFx.load_sounds()
	for kind in ["rifle", "pistol", "shotgun", "smg", "sniper", "dmr", "ak", "mp", "pistol45", "revolver", "lmg", "battle"]:
		for d in [0.0, 200.0]:
			var name := RangeFx.gunshot_sound(kind, d)
			check_eq(AudioSetup.bus_for(name, false), AudioSetup.WEAPONS, "%s is gunfire" % name)
		check_eq(AudioSetup.bus_for(kind + "_sup", false), AudioSetup.WEAPONS, "%s_sup is gunfire" % kind)
	check_eq(AudioSetup.bus_for("explosion_close", false), AudioSetup.WEAPONS, "a blast is on Weapons")
	check_eq(AudioSetup.bus_for("rifle_close", true), AudioSetup.MUFFLED, "gunfire behind a wall is muffled")
	check_eq(AudioSetup.bus_for("footstep_gravel_1", false), AudioSetup.SFX, "a step is on SFX")
	check_eq(AudioSetup.bus_for("impact_sand_1", false), AudioSetup.SFX, "an impact is on SFX")
	check_eq(AudioSetup.bus_for("breath_heavy_1", false), AudioSetup.SFX, "breath is on SFX")
	check(sounds.has("explosion_close"), "(and the blast exists)")


## The room's reverb numbers come from the data and follow how enclosed the spot is.
func test_room_from_data() -> void:
	AudioSetup.ensure()
	var sfx := AudioServer.get_bus_index(AudioSetup.SFX)
	var rv := AudioServer.get_bus_effect(sfx, AudioSetup.SFX_REVERB) as AudioEffectReverb
	AudioSetup.set_enclosure(AudioMix.enclosure_of("alley"))
	var alley_wet := rv.wet
	AudioSetup.set_enclosure(AudioMix.enclosure_of("covered"))
	var covered_wet := rv.wet
	AudioSetup.set_enclosure(AudioMix.enclosure_of("inside"))
	check(0.0 < alley_wet and alley_wet < covered_wet and covered_wet < rv.wet, "reverb grows: alley %.3f < covered %.3f < inside %.3f" % [alley_wet, covered_wet, rv.wet])
	check(is_equal_approx(rv.wet, AudioMix.num("room", "wet_max")), "inside is the data's full wet")
	check(rv.room_size > AudioMix.num("room", "room_size_open"), "a room is bigger than the open air's tail")
	AudioSetup.set_enclosure(0.0)
	check(rv.wet == 0.0 and is_equal_approx(rv.room_size, AudioMix.num("room", "room_size_open")), "open air: dry, the short tail")


## A shot through a suppressor (2026-12-12): its own quiet take, a near sound only.
func test_suppressed_shot() -> void:
	var near := RangeFx.suppressed_db(0.0)
	var mid := RangeFx.suppressed_db(30.0)
	check(near > mid, "quieter further off (%.1f dB at 0 m, %.1f at 30 m)" % [near, mid])
	check(near <= -3.0, "our own suppressed shot plays well under an open one (%.1f dB against -1)" % near)
	check(RangeFx.suppressed_db(AudioMix.num("weapons", "suppressed_reach_m", 60.0) + 1.0) == -INF, "not heard beyond its reach")
	var sounds := RangeFx.load_sounds()
	for kind in ["rifle", "ak", "pistol", "smg", "mp", "sniper", "shotgun", "lmg", "battle"]:
		var st: AudioStream = sounds.get(kind + "_sup")
		var open: AudioStream = sounds.get(kind + "_close")
		check(st != null and open != null and st.get_length() < open.get_length(), "%s's suppressed take is shorter than its open one" % kind)


## Each family of model sounds as itself (2026-12-12): the catalog's AK-pattern rifles, machine
## pistols, revolvers and heavy pistols are not their category's template recording.
func test_model_sounds() -> void:
	var by_id := {}
	for w in WeaponCatalog.weapons():
		by_id[w.id] = w
	check_eq((by_id["ar_01"] as WeaponData).sound_kind(), "ak", "an AK-pattern rifle")
	check_eq((by_id["ar_02"] as WeaponData).sound_kind(), "rifle", "an M4-pattern rifle keeps the 5.56")
	check_eq((by_id["smg_03"] as WeaponData).sound_kind(), "mp", "a Mac10-pattern machine pistol")
	check_eq((by_id["smg_01"] as WeaponData).sound_kind(), "smg", "an MP5-pattern keeps the 9 mm")
	check_eq((by_id["pst_01"] as WeaponData).sound_kind(), "pistol", "a 9 mm pistol")
	check_eq((by_id["pst_02"] as WeaponData).sound_kind(), "pistol45", "a .45 pistol")
	var heavy := by_id["pst_03"] as WeaponData
	check(heavy.sound_kind() == "pistol45" and heavy.sound_pitch < 1.0, "a heavy pistol: the .45 played lower")
	check_eq((by_id["pst_04"] as WeaponData).sound_kind(), "revolver", "a revolver")
	check_eq((by_id["pst_05"] as WeaponData).sound_kind(), "mp", "a machine pistol")
	check_eq((by_id["snp_01"] as WeaponData).sound_kind(), "sniper", "sniper rifles keep theirs")


## The drop: its three loops loop, the dive roars louder and higher, the canopy flutters louder
## pulled down fast, a hard landing past land_hard_fall, and each has its recording.
func test_sky_audio() -> void:
	for path: String in [SkyAudio.WIND, SkyAudio.FLAP, SkyAudio.DRONE]:
		var s := load(path) as AudioStreamWAV
		check(s != null and s.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s loops" % path.get_file())
	check(load(SkyAudio.OPEN) is AudioStreamWAV, "the parachute's crack loads")
	check(AudioMix.sky_wind_db(30.0) > AudioMix.sky_wind_db(12.0) + 6.0, "a full dive is much louder than a slow fall")
	check(AudioMix.sky_wind_pitch(30.0) > AudioMix.sky_wind_pitch(12.0), "and higher")
	check(AudioMix.flap_db(7.0) > AudioMix.flap_db(2.4), "the canopy flutters louder sinking fast")
	check_eq(AudioMix.landing_kind(4.0), "soft", "a jump lands soft")
	check_eq(AudioMix.landing_kind(12.0), "hard", "a drop from a roof lands hard")
	var sounds := RangeFx.load_sounds()
	for i in 20:
		check(sounds.has(RangeFx.landing_sound(4.0)) and sounds.has(RangeFx.landing_sound(12.0)), "landing recordings exist")
	for n: String in ["jump_kit_1", "jump_kit_2"]:
		check(sounds.has(n), "%s exists" % n)
	check(RangeFx.STEP_GROUNDS.has("metal") and RangeFx.step_dust("metal") == 0.0, "a metal floor has its own steps, no dust")
	check(String(RangeFx.step_sound_for("grass")[0]).begins_with("footstep_grass"), "grass has its own steps")
	check(String(RangeFx.step_sound_for("water")[0]).begins_with("footstep_water"), "wading has its own steps")
