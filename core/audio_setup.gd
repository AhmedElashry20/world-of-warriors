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
const AMBIENCE_LOWPASS := 0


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
	var lowpass := AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(AMBIENCE), lowpass)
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
	reverb.wet = 0.28 * amount
	var lowpass := AudioServer.get_bus_effect(amb, AMBIENCE_LOWPASS) as AudioEffectLowPassFilter
	lowpass.cutoff_hz = lerpf(20000.0, 900.0, pow(amount, 0.5))
