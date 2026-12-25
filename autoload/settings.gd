extends Node
## Player preferences, persisted to user://settings.cfg and validated on load.

signal changed

const PATH := "user://settings.cfg"
const LANGUAGES: Array[String] = ["ar", "en"]
const TRANSLATIONS: Array[String] = ["res://localization/strings.en.translation", "res://localization/strings.ar.translation"]

## Arabic first, whatever the device's own language (the owner, Nov 23: "الكلام بقا والصوت يكون
## عربي"); English when the player chooses it in the settings (language_chosen).
var language: String = "ar"
var language_chosen := false
var mouse_sensitivity: float = 0.25
var stick_sensitivity: float = 2.6
## The view's field of view across the screen's width, in degrees (as PUBG's and Call of Duty's:
## it was the height's, so 100 on a 2.28:1 phone was 140 across and stretched the weapon and the
## edges). FOV_MIN..FOV_MAX.
const FOV_MIN := 70.0
const FOV_MAX := 110.0
var fov: float = 90.0
var invert_y: bool = false
## 0 = low, 1 = medium, 2 = high, 3 = ultra (see env/quality.gd). Medium is the default.
var graphics: int = 1
## Lower the graphics tier by itself when a match runs too slowly (see AutoQuality); choosing a
## tier by hand turns it off.
var auto_graphics: bool = true
## Share of the screen resolution the 3D view is drawn at (0.5..1), on top of the tier's own.
var render_scale: float = 1.0
## For measuring on a device, not in the menus: parts of the graphics tier switched off, from
## settings.cfg [debug] perf_off = "haze,glow,msaa,shadows,grass,far,lod,scale,atlas,soft,clutter,worn,nimr,nimr_copy,nimr_parts,anim,bots,ao" (any of
## them; atlas: a 2048 shadow map, soft: the softest shadow filter's cheapest form).
## Kept as it was when the settings are saved.
var perf_off: PackedStringArray = []
## For measuring on a device: settings.cfg [debug] team_size = N plays team matches N against N
## (0: the mode's own). Kept as it was when the settings are saved.
var debug_team_size := 0
## As Call of Duty Mobile's graphics page: a frame-rate cap (0: none; 30 or 60 steadies a phone
## and saves its battery), real-time shadows (off: faster on a phone) and the view shaken by
## explosions.
var max_fps: int = 0
var shadows: bool = true
var screen_shake: bool = true
## The squad boarding the plane before a battle's loading screen (the owner, Dec 14), on by
## default; off goes straight to the loading screen.
var boarding_scene: bool = true
## The game's cost shown in the top line during a match (frame time, draw calls, triangles,
## video memory), so the numbers on a phone can be read off and reported.
## (On by default from v21, Dec 14: the owner could not find it, and his phone's numbers are what
## the work waits on. Kept under a new name, so an earlier "off" from before does not hide it.)
var perf_stats: bool = true
## The ping (signal bars and ms) in the top-left corner during a match, as PUBG Mobile keeps it.
var ping_shown: bool = true
## Marks round the crosshair for enemies heard (direction only), for those without headphones.
var sound_marks: bool = true
## The view a match starts in: third person over the shoulder (PUBG's; the owner, Dec 14: "the game
## doesn't have to start in first person, it can start in third"), or first. The view button
## (V, the eye) switches it and is remembered; aiming down the sights is first person either way.
var third_person: bool = true
const FPS_CHOICES: Array[int] = [0, 30, 60]
var master_volume: float = 0.8
## Shares of the master volume for gunfire and effects, and for wind and crowd (AudioSetup buses).
var sfx_volume: float = 1.0
var ambience_volume: float = 0.8
var music_volume: float = 0.6
## The lobby's how-to-play has been gone through (or skipped) once: not shown by itself again.
var tutorial_done: bool = false
## The newest version of the game he was told is out (UpdateCheck): said once.
var told_version := ""
## The opening film has been shown (scenes/boot/film.gd): once by itself, then from the settings.
var film_seen := false
## Voice chat's microphone, off until the player turns it on (opening it asks the device for leave).
var voice_mic: bool = false
## Phone controls (as the phone shooters offer): the buttons' size and opacity, the look speed
## while aiming as a share of the normal one, and a second fire button on the left.
var touch_size: float = 1.0
var touch_opacity: float = 0.75
var touch_aim_sensitivity: float = 0.55
## Aimed in through a magnifying scope (TouchControls.scoped): its own share, as the phone shooters'
## scope sensitivity.
var touch_scope_sensitivity: float = 0.45
## How far a drag turns the view on a phone (1: LOOK_PER_PIXEL per pixel at 720 px height).
var touch_look_sensitivity: float = 0.55
## What the soldier wears outside team matches (Outfits: top, pants, shoes, head).
var outfit := {"top": "default", "pants": "default", "shoes": "default", "head": "default"}
var touch_left_fire: bool = true
## The on-screen buttons' icons: the owner's flat white ones (PUBG's look) or his realistic ones.
var touch_real_icons: bool = false
## The phone buttons' pictures: 0 thin lines (the default since 2026-12-12, the owner asked for a
## lighter look, as the phone shooters'), 1 his flat white ones, 2 his realistic ones.
var touch_icon_style: int = 0
## The extra phone buttons (map, swap, view, free look and the two peeks) shown too; off, the
## screen keeps only what a fight needs (the minimap and the weapon bar open the map and swap).
var touch_more_buttons: bool = false
## Turning by swipe speed (TouchControls.turn_gain; 0 off, 1 most) and the look speed while firing
## as a share of the normal one.
var touch_turn_accel: float = 0.5
## How the phone fires (Call of Duty Mobile's fire modes): 0 "advanced", the fire button; 1
## "simple", it fires by itself while the crosshair is on an enemy (the fire button still works);
## 2 "ADS fire", the fire button aims down the sights as it fires.
var touch_fire_mode: int = 0
## Gyroscope aiming (PUBG Mobile's): 0 off, 1 while aiming down the sights, 2 always; and how far
## the view turns for a turn of the phone (1: as far as the phone).
var touch_gyro: int = 0
## The lobby's choice for "Go": the match mode and the map (a city district, or the town).
## (Battle first, Dec 13: v14 started in a team match, where nothing lies on the ground, and the
## owner found no loot. A setting saved before that is moved to battle once, see "battle_first".)
var lobby_mode: String = "op"
var lobby_map: String = "riyadh"
## The battle's squad: 1 alone, 2 a pair, 4 a squad.
var lobby_squad: int = 4
## The time of day of the next match (MatchTime.CHOICES), and the last one played at.
var lobby_time := "any"
var lobby_time_last := ""
## The squad the player plays with (Squads: a code shared with friends; "" for none). Sent to a team
## match's server so friends land on one team.
var squad_code: String = ""
## The lobby's loadout: the primary weapon's catalog index a match starts with (0 the rifle).
var loadout_primary: int = 0
## The story missions finished, by id, comma separated (the lobby's Story plays the next one).
var story_done: String = ""
## The story's checkpoints of a player with no character (StoryKeep's text).
var story_kept: String = ""
## What the lessons in play (Lessons) have been done, by id, comma separated.
var learnt: String = ""
## The most points made in a training round (TrainingDrill).
var drill_best: int = 0
## The war of armies' progress: chapters won per city ("riyadh:2,cairo:1"; WarCampaign).
var war_progress: String = ""
## The mission the lobby's Story plays (empty: the next not done).
var lobby_story: String = ""
## The difficulty level of the story (DifficultyLevels id): sent with Start, the server checks it.
var story_difficulty: String = "normal"
## How good the bots of a match are (BotBrain.skill_for): "easy" (the default, as PUBG Mobile's
## early matches), "normal" or "hard".
var bot_difficulty: String = "easy"
const BOT_LEVELS := ["easy", "normal", "hard"]
## Aim assist on touch (NetPlayer.aim_assist_turn): the look slows over an enemy and aiming down
## the sights draws it a little onto them.
var aim_assist: bool = true
## The phone's vibration in a match (Haptics): 0 none, 1 light, 2 full.
var touch_vibration: int = Haptics.FULL
var touch_gyro_sensitivity: float = 1.0
## Sensitivity presets (as Call of Duty Mobile's low / medium / high): the look speed, the look
## speed while aiming, the turn acceleration and the look speed while firing, set together.
const TOUCH_PRESETS := {
	"low": [0.35, 0.4, 0.25, 0.75],
	"medium": [0.55, 0.55, 0.5, 0.85],
	"high": [0.85, 0.7, 0.8, 0.95],
}
var touch_fire_sensitivity: float = 0.85
## Buttons the player moved (TouchLayoutEditor): name -> centre as a share of the screen.
var touch_layout: Dictionary = {}
## One button's size ("size:<name>") and see-through ("alpha:<name>") in the layout, within these.
const BUTTON_SIZE_MIN := 0.5
const BUTTON_SIZE_MAX := 1.6
const BUTTON_ALPHA_MIN := 0.2


func _ready() -> void:
	AudioSetup.ensure()
	_ensure_translations()
	load_settings()
	var forced := String(GameState.cli.get("lang", ""))
	if forced in LANGUAGES:
		language = forced
	# --wow-fov=N: the view's field of view for this run only (to see a phone's setting here).
	if GameState.cli.has("fov"):
		fov = clampf(float(GameState.cli["fov"]), FOV_MIN, FOV_MAX)
	# --wow-perf-off=a,b: parts switched off for this run only (a development build's), for
	# measuring what each costs on a device without editing its settings file.
	if OS.is_debug_build() and GameState.cli.has("perf-off"):
		perf_off = String(GameState.cli["perf-off"]).split(",", false)
		RigCopy.skip_all = "nimr_copy" in perf_off
		NimrModel.as_file = "nimr_parts" in perf_off
	apply()


## The language a settings file starts the game in: its own only when the player chose it in the
## settings, else Arabic (the device's language picked English on an English phone, and a file
## saved then kept it).
static func starting_language(saved: Variant, chosen: Variant) -> String:
	return String(saved) if chosen == true and saved is String and saved in LANGUAGES else "ar"


## Quality.cpu_test()'s time on this device (0: not measured yet), measured at each launch on a
## phone (load_settings) and shown by PerfScan.
static var cpu_test_usec := 0


## The tier this device starts on before any choice is saved (Quality.start_tier); headless runs
## (tests, the server) keep Medium.
## A phone left on automatic graphics that saved a tier above Low before its processor was looked at
## (v22 and earlier) is measured at each launch, and on a slow processor drops to Low: the owner's
## phone stayed on its saved tier at 8 frames a second, held by the processor (Dec 15).
static func slow_phone_tier(saved: int, auto: bool, phone: bool) -> int:
	if not auto or not phone or saved <= Quality.LOW:
		return saved
	if cpu_test_usec <= 0:
		cpu_test_usec = Quality.cpu_test()
	return Quality.LOW if cpu_test_usec >= Quality.CPU_SLOW_USEC else saved


## Phones go back to the automatic tier once, at the first launch of the build that raised
## AUTO_RESET: a tier chosen by hand in an earlier build is dropped and the device's own picked
## (first_tier), then lowered in play as ever (AutoQuality). (The owner, Dec 17, his phone on Ultra
## from an earlier choice at 15 fps: "هي تكون اتوماتك حسب الجهاز".) A choice made after that stays.
const AUTO_RESET := 1
static func back_to_auto(saved_reset: int, phone: bool) -> bool:
	return phone and saved_reset < AUTO_RESET


static func first_tier() -> int:
	if DisplayServer.get_name() == "headless":
		return Quality.MEDIUM
	var ram := float(OS.get_memory_info().get("physical", 0)) / (1024.0 * 1024.0 * 1024.0)
	cpu_test_usec = Quality.cpu_test()
	return Quality.start_tier(OS.has_feature("mobile"), RenderingServer.get_video_adapter_name(), ram, OS.get_processor_count(), cpu_test_usec)


func load_settings() -> void:
	language = "ar"
	language_chosen = false
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK or not cf.has_section_key("video", "graphics"):
		graphics = first_tier()
	if cf.load(PATH) != OK:
		return
	language = starting_language(cf.get_value("general", "language", null), cf.get_value("general", "language_chosen", false))
	language_chosen = language != "ar" or cf.get_value("general", "language_chosen", false) == true
	mouse_sensitivity = clampf(_num(cf.get_value("controls", "mouse_sensitivity", mouse_sensitivity), mouse_sensitivity), 0.05, 1.0)
	fov = clampf(_num(cf.get_value("video", "fov", fov), fov), FOV_MIN, FOV_MAX)
	invert_y = cf.get_value("controls", "invert_y", invert_y) == true
	graphics = clampi(int(_num(cf.get_value("video", "graphics", graphics), graphics)), 0, 3)
	render_scale = clampf(_num(cf.get_value("video", "render_scale", render_scale), render_scale), 0.5, 1.0)
	var dbg := debug_switches(cf, OS.is_debug_build())
	perf_off = dbg["perf_off"]
	RigCopy.skip_all = "nimr_copy" in perf_off
	NimrModel.as_file = "nimr_parts" in perf_off
	debug_team_size = dbg["team_size"]
	auto_graphics = cf.get_value("video", "auto_graphics", auto_graphics) == true
	var phone := OS.has_feature("mobile") and DisplayServer.get_name() != "headless"
	var to_auto := back_to_auto(int(_num(cf.get_value("video", "auto_reset", 0), 0)), phone)
	if to_auto:
		auto_graphics = true
		graphics = first_tier()
	# (Each launch on a phone, whatever tier is chosen: a slow processor steps the world as Low does,
	# Quality.slow_cpu.)
	if OS.has_feature("mobile") and DisplayServer.get_name() != "headless" and cpu_test_usec <= 0:
		cpu_test_usec = Quality.cpu_test()
	graphics = slow_phone_tier(graphics, auto_graphics, OS.has_feature("mobile") and DisplayServer.get_name() != "headless")
	max_fps = int(_num(cf.get_value("video", "max_fps", max_fps), max_fps))
	if not max_fps in FPS_CHOICES:
		max_fps = 0
	shadows = cf.get_value("video", "shadows", shadows) == true
	screen_shake = cf.get_value("video", "screen_shake", screen_shake) == true
	boarding_scene = cf.get_value("video", "boarding_scene", boarding_scene) == true
	perf_stats = cf.get_value("video", "perf_box", perf_stats) == true
	ping_shown = cf.get_value("video", "ping_shown", ping_shown) == true
	sound_marks = cf.get_value("audio", "sound_marks", sound_marks) == true
	third_person = cf.get_value("controls", "third_person", third_person) == true
	master_volume = clampf(_num(cf.get_value("audio", "master_volume", master_volume), master_volume), 0.0, 1.0)
	sfx_volume = clampf(_num(cf.get_value("audio", "sfx_volume", sfx_volume), sfx_volume), 0.0, 1.0)
	ambience_volume = clampf(_num(cf.get_value("audio", "ambience_volume", ambience_volume), ambience_volume), 0.0, 1.0)
	music_volume = clampf(_num(cf.get_value("audio", "music_volume", music_volume), music_volume), 0.0, 1.0)
	tutorial_done = cf.get_value("tutorial", "done", tutorial_done) == true
	film_seen = cf.get_value("tutorial", "film_seen", film_seen) == true
	told_version = String(cf.get_value("tutorial", "told_version", told_version))
	voice_mic = cf.get_value("voice", "mic", voice_mic) == true
	touch_size = clampf(_num(cf.get_value("touch", "size", touch_size), touch_size), 0.7, 1.4)
	touch_opacity = clampf(_num(cf.get_value("touch", "opacity", touch_opacity), touch_opacity), 0.3, 1.0)
	touch_aim_sensitivity = clampf(_num(cf.get_value("touch", "aim_sensitivity", touch_aim_sensitivity), touch_aim_sensitivity), 0.2, 1.0)
	touch_scope_sensitivity = clampf(_num(cf.get_value("touch", "scope_sensitivity", touch_scope_sensitivity), touch_scope_sensitivity), 0.1, 1.0)
	touch_left_fire = cf.get_value("touch", "left_fire", touch_left_fire) == true
	touch_real_icons = cf.get_value("touch", "real_icons", touch_real_icons) == true
	touch_icon_style = clampi(int(_num(cf.get_value("touch", "icon_style", 2 if touch_real_icons else 0), 0)), 0, 2)
	touch_real_icons = touch_icon_style == 2
	touch_more_buttons = cf.get_value("touch", "more_buttons", touch_more_buttons) == true
	touch_look_sensitivity = clampf(_num(cf.get_value("touch", "look_sensitivity", touch_look_sensitivity), touch_look_sensitivity), 0.15, 1.5)
	touch_layout = _layout(cf.get_value("touch", "layout", {}))
	touch_turn_accel = clampf(_num(cf.get_value("touch", "turn_accel", touch_turn_accel), touch_turn_accel), 0.0, 1.0)
	touch_fire_mode = clampi(int(_num(cf.get_value("touch", "fire_mode", touch_fire_mode), touch_fire_mode)), 0, 2)
	touch_gyro = clampi(int(_num(cf.get_value("touch", "gyro", touch_gyro), touch_gyro)), 0, 2)
	lobby_mode = String(cf.get_value("lobby", "mode", lobby_mode))
	if not cf.has_section_key("lobby", "battle_first"):
		lobby_mode = "op"
	lobby_map = String(cf.get_value("lobby", "map", lobby_map))
	# (Saved as "squad_size" since Dec 14: under "squad" the squad's code was written over it, so
	# the Solo / Duo / Squad choice came back as a squad of four at every start.)
	lobby_squad = int(_num(cf.get_value("lobby", "squad_size", 4), 4))
	if not lobby_squad in [1, 2, 4]:
		lobby_squad = 4
	lobby_time = MatchTime.clean(String(cf.get_value("lobby", "time", "any")))
	lobby_time_last = String(cf.get_value("lobby", "time_last", ""))
	squad_code = Squads.clean(cf.get_value("lobby", "squad", ""))
	loadout_primary = int(_num(cf.get_value("lobby", "primary", loadout_primary), loadout_primary))
	story_done = String(cf.get_value("story", "done", story_done))
	story_kept = String(cf.get_value("story", "kept", story_kept))
	drill_best = maxi(int(cf.get_value("training", "best", drill_best)), 0)
	learnt = String(cf.get_value("training", "learnt", learnt))
	war_progress = WarCampaign.dump(WarCampaign.parse(String(cf.get_value("war", "progress", war_progress))))
	lobby_story = String(cf.get_value("story", "chosen", lobby_story))
	story_difficulty = DifficultyLevels.normalize(cf.get_value("story", "difficulty", story_difficulty))
	bot_difficulty = String(cf.get_value("match", "bots", bot_difficulty))
	if not bot_difficulty in BOT_LEVELS:
		bot_difficulty = "easy"
	aim_assist = bool(cf.get_value("touch", "aim_assist", aim_assist))
	touch_vibration = clampi(int(cf.get_value("touch", "vibration", touch_vibration)), 0, Haptics.LEVELS - 1)
	Haptics.level = touch_vibration
	var worn := {}
	for slot in Outfits.SLOTS:
		worn[slot] = cf.get_value("outfit", slot, "default")
	outfit = Outfits.clean(worn)
	touch_gyro_sensitivity = clampf(_num(cf.get_value("touch", "gyro_sensitivity", touch_gyro_sensitivity), touch_gyro_sensitivity), 0.3, 3.0)
	touch_fire_sensitivity = clampf(_num(cf.get_value("touch", "fire_sensitivity", touch_fire_sensitivity), touch_fire_sensitivity), 0.3, 1.5)
	# (Saved once everything above is read back, so nothing of the player's is written over.)
	if to_auto:
		save_settings()


## The [debug] section's switches (what is not drawn or stepped, for measuring; the team size):
## a development build's only. In a released game a settings file is the player's to edit, and
## "grass" or "haze" switched off there is seeing whoever lies in it.
static func debug_switches(cf: ConfigFile, debug_build: bool) -> Dictionary:
	if not debug_build:
		return {"perf_off": PackedStringArray(), "team_size": 0}
	return {"perf_off": String(cf.get_value("debug", "perf_off", "")).split(",", false),
		"team_size": clampi(int(cf.get_value("debug", "team_size", 0)), 0, 50)}


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("general", "language", language)
	cf.set_value("general", "language_chosen", language_chosen)
	cf.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cf.set_value("controls", "invert_y", invert_y)
	cf.set_value("video", "fov", fov)
	cf.set_value("video", "graphics", graphics)
	cf.set_value("video", "render_scale", render_scale)
	if not perf_off.is_empty():
		cf.set_value("debug", "perf_off", ",".join(perf_off))
	if debug_team_size > 0:
		cf.set_value("debug", "team_size", debug_team_size)
	cf.set_value("video", "auto_graphics", auto_graphics)
	cf.set_value("video", "auto_reset", AUTO_RESET)
	cf.set_value("video", "max_fps", max_fps)
	cf.set_value("video", "shadows", shadows)
	cf.set_value("video", "screen_shake", screen_shake)
	cf.set_value("video", "boarding_scene", boarding_scene)
	cf.set_value("video", "perf_box", perf_stats)
	cf.set_value("video", "ping_shown", ping_shown)
	cf.set_value("audio", "sound_marks", sound_marks)
	cf.set_value("controls", "third_person", third_person)
	cf.set_value("audio", "master_volume", master_volume)
	cf.set_value("audio", "sfx_volume", sfx_volume)
	cf.set_value("audio", "ambience_volume", ambience_volume)
	cf.set_value("audio", "music_volume", music_volume)
	cf.set_value("tutorial", "done", tutorial_done)
	cf.set_value("tutorial", "told_version", told_version)
	cf.set_value("tutorial", "film_seen", film_seen)
	cf.set_value("voice", "mic", voice_mic)
	cf.set_value("touch", "size", touch_size)
	cf.set_value("touch", "opacity", touch_opacity)
	cf.set_value("touch", "aim_sensitivity", touch_aim_sensitivity)
	cf.set_value("touch", "scope_sensitivity", touch_scope_sensitivity)
	cf.set_value("touch", "left_fire", touch_left_fire)
	cf.set_value("touch", "real_icons", touch_real_icons)
	cf.set_value("touch", "icon_style", touch_icon_style)
	cf.set_value("touch", "more_buttons", touch_more_buttons)
	cf.set_value("touch", "look_sensitivity", touch_look_sensitivity)
	cf.set_value("touch", "layout", touch_layout)
	cf.set_value("touch", "turn_accel", touch_turn_accel)
	cf.set_value("touch", "fire_mode", touch_fire_mode)
	cf.set_value("touch", "gyro", touch_gyro)
	cf.set_value("touch", "aim_assist", aim_assist)
	cf.set_value("touch", "vibration", touch_vibration)
	cf.set_value("match", "bots", bot_difficulty)
	cf.set_value("lobby", "mode", lobby_mode)
	cf.set_value("lobby", "battle_first", true)
	cf.set_value("lobby", "map", lobby_map)
	cf.set_value("lobby", "squad_size", lobby_squad)
	cf.set_value("lobby", "time", lobby_time)
	cf.set_value("lobby", "time_last", lobby_time_last)
	cf.set_value("lobby", "squad", squad_code)
	cf.set_value("lobby", "primary", loadout_primary)
	if not story_done.is_empty():
		cf.set_value("story", "done", story_done)
	if not story_kept.is_empty():
		cf.set_value("story", "kept", story_kept)
	if not learnt.is_empty():
		cf.set_value("training", "learnt", learnt)
	if drill_best > 0:
		cf.set_value("training", "best", drill_best)
	if not war_progress.is_empty():
		cf.set_value("war", "progress", war_progress)
	if not lobby_story.is_empty():
		cf.set_value("story", "chosen", lobby_story)
	if story_difficulty != "normal":
		cf.set_value("story", "difficulty", story_difficulty)
	cf.set_value("touch", "gyro_sensitivity", touch_gyro_sensitivity)
	cf.set_value("touch", "fire_sensitivity", touch_fire_sensitivity)
	for slot in Outfits.SLOTS:
		cf.set_value("outfit", slot, String(outfit.get(slot, "default")))
	cf.save(PATH)


func apply() -> void:
	TranslationServer.set_locale(language)
	Engine.max_fps = max_fps
	for pair: Array in [["Master", master_volume], [AudioSetup.SFX, sfx_volume], [AudioSetup.AMBIENCE, ambience_volume], [AudioSetup.MUSIC, music_volume]]:
		var bus := AudioServer.get_bus_index(pair[0])
		if bus >= 0:
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(pair[1], 0.0001)))
	changed.emit()


## Sets the four touch sensitivities to preset `name` (TOUCH_PRESETS) and saves.
func apply_touch_preset(name: String) -> void:
	var v: Array = TOUCH_PRESETS.get(name, [])
	if v.is_empty():
		return
	touch_look_sensitivity = v[0]
	touch_aim_sensitivity = v[1]
	touch_turn_accel = v[2]
	touch_fire_sensitivity = v[3]
	save_settings()
	apply()


## The preset the touch sensitivities match now, or "custom".
func touch_preset() -> String:
	for name: String in TOUCH_PRESETS:
		var v: Array = TOUCH_PRESETS[name]
		if is_equal_approx(touch_look_sensitivity, v[0]) and is_equal_approx(touch_aim_sensitivity, v[1]) \
				and is_equal_approx(touch_turn_accel, v[2]) and is_equal_approx(touch_fire_sensitivity, v[3]):
			return name
	return "custom"


func set_value(key: String, value: Variant) -> void:
	match key:
		"language":
			if value in LANGUAGES:
				language = value
				language_chosen = true
		"mouse_sensitivity":
			mouse_sensitivity = clampf(float(value), 0.05, 1.0)
		"fov":
			fov = clampf(float(value), FOV_MIN, FOV_MAX)
		"invert_y":
			invert_y = bool(value)
		"graphics":
			graphics = clampi(int(value), 0, 3)
			auto_graphics = false
		"auto_graphics":
			auto_graphics = bool(value)
		"max_fps":
			max_fps = int(value) if int(value) in FPS_CHOICES else 0
		"shadows":
			shadows = bool(value)
		"screen_shake":
			screen_shake = bool(value)
		"boarding_scene":
			boarding_scene = bool(value)
		"perf_stats":
			perf_stats = bool(value)
		"ping_shown":
			ping_shown = bool(value)
		"sound_marks":
			sound_marks = bool(value)
		"third_person":
			third_person = bool(value)
		"render_scale":
			render_scale = clampf(float(value), 0.5, 1.0)
		"master_volume":
			master_volume = clampf(float(value), 0.0, 1.0)
		"sfx_volume":
			sfx_volume = clampf(float(value), 0.0, 1.0)
		"ambience_volume":
			ambience_volume = clampf(float(value), 0.0, 1.0)
		"music_volume":
			music_volume = clampf(float(value), 0.0, 1.0)
		"film_seen":
			film_seen = value == true
		"told_version":
			told_version = String(value)
		"tutorial_done":
			tutorial_done = bool(value)
		"voice_mic":
			voice_mic = bool(value)
		"touch_size":
			touch_size = clampf(float(value), 0.7, 1.4)
		"touch_opacity":
			touch_opacity = clampf(float(value), 0.3, 1.0)
		"touch_aim_sensitivity":
			touch_aim_sensitivity = clampf(float(value), 0.2, 1.0)
		"touch_scope_sensitivity":
			touch_scope_sensitivity = clampf(float(value), 0.1, 1.0)
		"touch_left_fire":
			touch_left_fire = bool(value)
		"touch_real_icons":
			touch_real_icons = bool(value)
			touch_icon_style = 2 if touch_real_icons else 0
		"touch_icon_style":
			touch_icon_style = clampi(int(value), 0, 2)
			touch_real_icons = touch_icon_style == 2
		"touch_more_buttons":
			touch_more_buttons = bool(value)
		"touch_look_sensitivity":
			touch_look_sensitivity = clampf(float(value), 0.15, 1.5)
		"touch_layout":
			touch_layout = _layout(value)
		"touch_turn_accel":
			touch_turn_accel = clampf(float(value), 0.0, 1.0)
		"touch_fire_mode":
			touch_fire_mode = clampi(int(value), 0, 2)
		"lobby_mode":
			lobby_mode = String(value)
		"lobby_map":
			lobby_map = String(value)
		"lobby_squad":
			lobby_squad = int(value) if int(value) in [1, 2, 4] else 4
		"lobby_time":
			lobby_time = MatchTime.clean(String(value))
		"lobby_time_last":
			lobby_time_last = String(value)
		"squad_code":
			squad_code = Squads.clean(value)
		"loadout_primary":
			loadout_primary = int(value)
		"story_done":
			story_done = String(value)
		"story_kept":
			story_kept = String(value)
		"learnt":
			learnt = String(value)
		"drill_best":
			drill_best = maxi(int(value), 0)
		"war_progress":
			war_progress = WarCampaign.dump(WarCampaign.parse(String(value)))
		"lobby_story":
			lobby_story = String(value)
		"story_difficulty":
			story_difficulty = DifficultyLevels.normalize(value)
		"touch_gyro":
			touch_gyro = clampi(int(value), 0, 2)
		"bot_difficulty":
			bot_difficulty = String(value) if String(value) in BOT_LEVELS else "easy"
		"aim_assist":
			aim_assist = bool(value)
		"touch_vibration":
			touch_vibration = clampi(int(value), 0, Haptics.LEVELS - 1)
			Haptics.level = touch_vibration
			# (Felt as it is chosen.)
			Haptics.play("kill")
		"touch_gyro_sensitivity":
			touch_gyro_sensitivity = clampf(float(value), 0.3, 3.0)
		"touch_fire_sensitivity":
			touch_fire_sensitivity = clampf(float(value), 0.3, 1.5)
		_:
			push_warning("Unknown setting: %s" % key)
			return
	save_settings()
	apply()


## Only names with a centre inside the screen (shares 0..1) are kept.
func _layout(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k: Variant in v:
			var p: Variant = v[k]
			if k is String and p is Vector2 and p.x >= 0.0 and p.x <= 1.0 and p.y >= 0.0 and p.y <= 1.0:
				out[k] = p
			# Each button's own size and see-through (the layout editor's sliders, as PUBG's).
			elif k is String and (p is float or p is int) and is_finite(float(p)):
				if String(k).begins_with("size:"):
					out[k] = clampf(float(p), BUTTON_SIZE_MIN, BUTTON_SIZE_MAX)
				elif String(k).begins_with("alpha:"):
					out[k] = clampf(float(p), BUTTON_ALPHA_MIN, 1.0)
	return out


func _num(v: Variant, fallback: float) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else fallback


## Project settings already list the translations; this covers runs where they were not loaded.
func _ensure_translations() -> void:
	if TranslationServer.get_loaded_locales().has("ar"):
		return
	for p in TRANSLATIONS:
		if ResourceLoader.exists(p):
			TranslationServer.add_translation(load(p))
