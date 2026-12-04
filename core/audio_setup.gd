class_name AudioSetup
extends RefCounted
## The audio buses, made at startup (as InputSetup does for controls), so every scene and test
## finds the same layout:
##   Master    a limiter last, so a grenade next to gunfire does not clip
##   SFX       weapons, impacts, steps: a room reverb that is dry outdoors and opens up indoors
##   Ambience  wind and crowd: a low-pass that closes indoors (heard through the walls)
##   UI        hit markers and menu sounds, untouched by the room
##   Music     the lobby's, the loading screen's and the plane's music (GameState.play_music)
##   Voice     the other players' voices (voice chat: Voice), untouched by the room
##   Weapons   gunfire and blasts: a compressor, then into SFX (room, dust and water as the rest)
##   Muffled   a world sound heard through a wall (RangeFx.occluded): a low-pass, then into SFX
##   Mic       the microphone, read by VoiceMic through a capture effect; muted (one does not hear
##             oneself)
##   Radio     the story's radio lines (VoiceLines): a radio's narrow band and a little grit, into
##             Voice
## Volumes per bus come from Settings.

const SFX := "SFX"
const AMBIENCE := "Ambience"
const UI := "UI"
const MUSIC := "Music"
const VOICE := "Voice"
const MUFFLED := "Muffled"
## Gunfire and blasts: glued by a compressor so a burst does not bury the steps, into SFX (its room, dust and
## water as the rest).
const WEAPONS := "Weapons"
const MIC := "Mic"
const RADIO := "Radio"
## The radio's band (Hz): a handset's speaker passes about 300 to 3400.
const RADIO_LOW := 320.0
const RADIO_HIGH := 3400.0
## The capture effect's slot on the Mic bus.
const MIC_CAPTURE := 0
## The low-pass a wall puts on a sound behind it, and how much quieter it is.
const MUFFLED_CUTOFF := 900.0
const MUFFLED_DB := -7.0
## Effect slots (by index on their bus).
const SFX_REVERB := 0
## A haboob's dust over the world's sounds (HaboobView): a low-pass on SFX after the room's reverb.
const SFX_DUST := 1
## And its loudness (an amplifier: the bus's own volume is the player's setting).
const SFX_DUST_GAIN := 2
const AMBIENCE_LOWPASS := 0
## Ears in the water (set_underwater): a low-pass and a level on SFX, and on Ambience, after the
## slots above (the room's and the dust's are rewritten every frame, so these have their own).
const SFX_WATER_LOW := 3
const SFX_WATER_GAIN := 4
## A near blast's ducking of the world's sounds (set_blast_duck), its own amplifier.
const SFX_DUCK := 5
const AMBIENCE_WATER_LOW := 1
const AMBIENCE_WATER_GAIN := 2
## How far under the water the listener is now, and how deep the blast's ducking (for tests).
static var underwater := 0.0
static var duck := 0.0


static func ensure() -> void:
	if AudioServer.get_bus_index(SFX) >= 0:
		return
	var master := AudioServer.get_bus_index("Master")
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(master, limiter)
	for bus_name in [SFX, AMBIENCE, UI, MUSIC, VOICE]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
	var reverb := AudioEffectReverb.new()
	reverb.room_size = 0.35
	reverb.damping = 0.6
	reverb.spread = 0.8
	reverb.predelay_msec = 12.0
	reverb.dry = 1.0
	reverb.wet = 0.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(SFX), reverb)
	var dust := AudioEffectLowPassFilter.new()
	dust.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(SFX), dust)
	AudioServer.add_bus_effect(AudioServer.get_bus_index(SFX), AudioEffectAmplify.new())
	# Water, then the blast's duck: off (and not run) until used.
	AudioServer.add_bus_effect(AudioServer.get_bus_index(SFX), AudioEffectLowPassFilter.new())
	AudioServer.add_bus_effect(AudioServer.get_bus_index(SFX), AudioEffectAmplify.new())
	AudioServer.add_bus_effect(AudioServer.get_bus_index(SFX), AudioEffectAmplify.new())
	for slot in [SFX_WATER_LOW, SFX_WATER_GAIN, SFX_DUCK]:
		AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(SFX), slot, false)
	var lowpass := AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(AMBIENCE), lowpass)
	AudioServer.add_bus_effect(AudioServer.get_bus_index(AMBIENCE), AudioEffectLowPassFilter.new())
	AudioServer.add_bus_effect(AudioServer.get_bus_index(AMBIENCE), AudioEffectAmplify.new())
	for slot in [AMBIENCE_WATER_LOW, AMBIENCE_WATER_GAIN]:
		AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(AMBIENCE), slot, false)
	# Through a wall: muffled, then into SFX (its room as everything else's).
	AudioServer.add_bus()
	var m := AudioServer.bus_count - 1
	AudioServer.set_bus_name(m, MUFFLED)
	AudioServer.set_bus_send(m, SFX)
	AudioServer.set_bus_volume_db(m, MUFFLED_DB)
	var wall := AudioEffectLowPassFilter.new()
	wall.cutoff_hz = MUFFLED_CUTOFF
	wall.resonance = 0.4
	AudioServer.add_bus_effect(m, wall)
	# Gunfire and blasts: their own level and a compressor, then SFX's room as everything else's.
	AudioServer.add_bus()
	var w := AudioServer.bus_count - 1
	AudioServer.set_bus_name(w, WEAPONS)
	AudioServer.set_bus_send(w, SFX)
	AudioServer.set_bus_volume_db(w, AudioMix.num("weapons", "bus_db", 0.0))
	var comp := AudioEffectCompressor.new()
	comp.threshold = AudioMix.num("weapons", "threshold_db", -14.0)
	comp.ratio = AudioMix.num("weapons", "ratio", 3.0)
	comp.attack_us = AudioMix.num("weapons", "attack_us", 400.0)
	comp.release_ms = AudioMix.num("weapons", "release_ms", 180.0)
	comp.gain = AudioMix.num("weapons", "gain_db", 2.0)
	AudioServer.add_bus_effect(w, comp)
	# The microphone: captured for voice chat, never played back.
	AudioServer.add_bus()
	var mic := AudioServer.bus_count - 1
	AudioServer.set_bus_name(mic, MIC)
	AudioServer.set_bus_mute(mic, true)
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 0.5
	AudioServer.add_bus_effect(mic, capture)
	# The radio: its band, then a little grit, into Voice (the voices' volume).
	AudioServer.add_bus()
	var radio := AudioServer.bus_count - 1
	AudioServer.set_bus_name(radio, RADIO)
	AudioServer.set_bus_send(radio, VOICE)
	var low := AudioEffectHighPassFilter.new()
	low.cutoff_hz = RADIO_LOW
	AudioServer.add_bus_effect(radio, low)
	var high := AudioEffectLowPassFilter.new()
	high.cutoff_hz = RADIO_HIGH
	AudioServer.add_bus_effect(radio, high)
	var grit := AudioEffectDistortion.new()
	grit.mode = AudioEffectDistortion.MODE_CLIP
	grit.drive = 0.18
	grit.pre_gain = 2.0
	grit.post_gain = -3.0
	AudioServer.add_bus_effect(radio, grit)


## How the room sounds: 0 open air, 1 inside a house (reverb, ambience muffled); a covered souq
## is in between.
static func set_enclosure(amount: float) -> void:
	var sfx := AudioServer.get_bus_index(SFX)
	var amb := AudioServer.get_bus_index(AMBIENCE)
	if sfx < 0 or amb < 0:
		return
	var reverb := AudioServer.get_bus_effect(sfx, SFX_REVERB) as AudioEffectReverb
	reverb.wet = AudioMix.num("room", "wet_max", 0.28) * amount
	# A closed-in spot is a bigger, livelier room than the open air's own short tail.
	reverb.room_size = lerpf(AudioMix.num("room", "room_size_open", 0.35), AudioMix.num("room", "room_size_inside", 0.55), amount)
	reverb.damping = lerpf(AudioMix.num("room", "damping_open", 0.6), AudioMix.num("room", "damping_inside", 0.4), amount)
	var lowpass := AudioServer.get_bus_effect(amb, AMBIENCE_LOWPASS) as AudioEffectLowPassFilter
	lowpass.cutoff_hz = lerpf(AudioMix.num("room", "ambience_cutoff_open", 20000.0), AudioMix.num("room", "ambience_cutoff_inside", 900.0), pow(amount, 0.5))


## How thick a haboob's dust is where the listener stands (0 clear .. 1 the thick of it): the
## world's sounds dulled and quieter under the wind's roar.
static func set_dust(amount: float) -> void:
	var sfx := AudioServer.get_bus_index(SFX)
	if sfx < 0 or AudioServer.get_bus_effect_count(sfx) <= SFX_DUST_GAIN:
		return
	# (Full by two thirds of the thick of it: a gust that thins the dust lets a little through.)
	var k := clampf(amount * 1.5, 0.0, 1.0)
	var low := AudioServer.get_bus_effect(sfx, SFX_DUST) as AudioEffectLowPassFilter
	if low:
		low.cutoff_hz = lerpf(20000.0, 1400.0, pow(k, 0.6))
	var gain := AudioServer.get_bus_effect(sfx, SFX_DUST_GAIN) as AudioEffectAmplify
	if gain:
		gain.volume_db = -8.0 * k


## The ears at the water's edge (0 dry .. 1 under): everything dulled and quieter, the wind and the
## crowd more so. Off (the effects not run) at 0.
static func set_underwater(amount: float) -> void:
	var sfx := AudioServer.get_bus_index(SFX)
	var amb := AudioServer.get_bus_index(AMBIENCE)
	if sfx < 0 or amb < 0 or AudioServer.get_bus_effect_count(sfx) <= SFX_DUCK or AudioServer.get_bus_effect_count(amb) <= AMBIENCE_WATER_GAIN:
		return
	underwater = clampf(amount, 0.0, 1.0)
	var on := underwater > 0.001
	var cutoff := AudioMix.num("underwater", "cutoff_hz", 650.0)
	var k := pow(underwater, 0.6)
	for pair: Array in [[sfx, SFX_WATER_LOW, SFX_WATER_GAIN, "sfx_db"], [amb, AMBIENCE_WATER_LOW, AMBIENCE_WATER_GAIN, "ambience_db"]]:
		AudioServer.set_bus_effect_enabled(pair[0], pair[1], on)
		AudioServer.set_bus_effect_enabled(pair[0], pair[2], on)
		var low := AudioServer.get_bus_effect(pair[0], pair[1]) as AudioEffectLowPassFilter
		# (Pitch is logarithmic: the cutoff falls by octaves, not by steps of Hz.)
		low.cutoff_hz = 20000.0 * pow(cutoff / 20000.0, k)
		(AudioServer.get_bus_effect(pair[0], pair[2]) as AudioEffectAmplify).volume_db = AudioMix.num("underwater", pair[3], -6.0) * underwater


## A blast close by has the ears ringing: the world's sounds ducked (0 none .. 1 full). Off at 0.
static func set_blast_duck(amount: float) -> void:
	var sfx := AudioServer.get_bus_index(SFX)
	if sfx < 0 or AudioServer.get_bus_effect_count(sfx) <= SFX_DUCK:
		return
	duck = clampf(amount, 0.0, 1.0)
	AudioServer.set_bus_effect_enabled(sfx, SFX_DUCK, duck > 0.001)
	(AudioServer.get_bus_effect(sfx, SFX_DUCK) as AudioEffectAmplify).volume_db = AudioMix.num("blast", "duck_db", -14.0) * duck


## The bus a world sound plays on: through a wall it is Muffled (whatever it is), else Weapons for
## gunfire and blasts (their names begin with a weapon kind: "rifle_close", "explosion_far"),
## else SFX.
static func bus_for(sound: String, occluded: bool) -> String:
	if occluded:
		return MUFFLED
	var prefixes: Variant = (AudioMix.data().get("weapons", {}) as Dictionary).get("prefixes", [])
	for prefix: String in prefixes:
		if sound.begins_with(prefix + "_"):
			return WEAPONS
	return SFX
