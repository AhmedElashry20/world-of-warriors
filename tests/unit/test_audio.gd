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
	check_eq(kinds.keys().size(), 6, "six kinds of shot: %s" % str(kinds.keys()))
	for kind: String in kinds:
		for d in [0.0, 200.0]:
			check(sounds.has(RangeFx.gunshot_sound(kind, d)), "%s at %.0f m has a recording" % [kind, d])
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
	check(AudioServer.bus_count == 9 and AudioServer.get_bus_index(AudioSetup.MUSIC) > 0 and AudioServer.get_bus_index(AudioSetup.VOICE) > 0,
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
	for path: String in [Ambience.WIND, Ambience.CROWD, RainFx.SOUND]:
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
	for path: String in [Ambience.WIND, Ambience.CROWD, Ambience.TRAFFIC, RainFx.SOUND]:
		var w := Ambience.looped(path) as AudioStreamWAV
		var samples := int(round(w.get_length() * w.mix_rate))
		# The last sample's index, inside the data: the sample count itself (as it was set at run
		# time) is one past the end, and an Android phone's mixer crashed reading there.
		check(w.loop_end == samples - 1 and w.loop_begin == 0, "%s loops over the whole file, its end inside the data (%d of %d samples)" % [path.get_file(), w.loop_end, samples])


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
