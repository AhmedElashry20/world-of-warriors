extends Node
## Player preferences, persisted to user://settings.cfg and validated on load.

signal changed

const PATH := "user://settings.cfg"
const LANGUAGES: Array[String] = ["ar", "en"]
const TRANSLATIONS: Array[String] = ["res://localization/strings.en.translation", "res://localization/strings.ar.translation"]

var language: String = "ar"
var mouse_sensitivity: float = 0.25
var stick_sensitivity: float = 2.6
## The view's field of view across the screen's width, in degrees (as PUBG's and Call of Duty's:
## it was the height's, so 100 on a 2.28:1 phone was 140 across and stretched the weapon and the
## edges). FOV_MIN..FOV_MAX.
const FOV_MIN := 70.0
const FOV_MAX := 110.0
var fov: float = 90.0
var invert_y: bool = false
## 0 = low, 1 = medium, 2 = high, 3 = ultra, 4 = cinematic (Forward+, see env/quality.gd).
## Medium is the default.
var graphics: int = 1
## Cinematic was chosen (or left) this session: the renderer changes at the next launch.
var renderer_restart := false
## The last launch asked for Forward+ and this device could not start it: back on Ultra.
var renderer_fell_back := false
## Lower the graphics tier by itself when a match runs too slowly (see AutoQuality); choosing a
## tier by hand turns it off.
var auto_graphics: bool = true
## Share of the screen resolution the 3D view is drawn at (0.5..1), on top of the tier's own.
var render_scale: float = 1.0
## For measuring on a device, not in the menus: parts of the graphics tier switched off, from
## settings.cfg [debug] perf_off = "haze,glow,msaa,shadows,grass,far,lod,scale,atlas,soft,clutter,worn,nimr,anim,bots" (any of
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
const FPS_CHOICES: Array[int] = [0, 30, 60]
var master_volume: float = 0.8
## Shares of the master volume for gunfire and effects, and for wind and crowd (AudioSetup buses).
var sfx_volume: float = 1.0
var ambience_volume: float = 0.8
var music_volume: float = 0.6
## The lobby's how-to-play has been gone through (or skipped) once: not shown by itself again.
var tutorial_done: bool = false
## Phone controls (as the phone shooters offer): the buttons' size and opacity, the look speed
## while aiming as a share of the normal one, and a second fire button on the left.
var touch_size: float = 1.0
var touch_opacity: float = 0.75
var touch_aim_sensitivity: float = 0.55
## How far a drag turns the view on a phone (1: LOOK_PER_PIXEL per pixel at 720 px height).
var touch_look_sensitivity: float = 0.55
var touch_left_fire: bool = true
## The on-screen buttons' icons: the owner's flat white ones (PUBG's look) or his realistic ones.
var touch_real_icons: bool = false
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
var lobby_mode: String = "tdm"
var lobby_map: String = "riyadh"
## The lobby's loadout: the primary weapon's catalog index a match starts with (0 the rifle).
var loadout_primary: int = 0
## The story missions finished, by id, comma separated (the lobby's Story plays the next one).
var story_done: String = ""
## The mission the lobby's Story plays (empty: the next not done).
var lobby_story: String = ""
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


func _ready() -> void:
	AudioSetup.ensure()
	_ensure_translations()
	load_settings()
	_check_renderer()
	var forced := String(GameState.cli.get("lang", ""))
	if forced in LANGUAGES:
		language = forced
	# --wow-fov=N: the view's field of view for this run only (to see a phone's setting here).
	if GameState.cli.has("fov"):
		fov = clampf(float(GameState.cli["fov"]), FOV_MIN, FOV_MAX)
	apply()


func load_settings() -> void:
	var os_lang := OS.get_locale_language()
	language = os_lang if os_lang in LANGUAGES else "ar"
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	var lang: Variant = cf.get_value("general", "language", language)
	if lang is String and lang in LANGUAGES:
		language = lang
	mouse_sensitivity = clampf(_num(cf.get_value("controls", "mouse_sensitivity", mouse_sensitivity), mouse_sensitivity), 0.05, 1.0)
	fov = clampf(_num(cf.get_value("video", "fov", fov), fov), FOV_MIN, FOV_MAX)
	invert_y = cf.get_value("controls", "invert_y", invert_y) == true
	graphics = clampi(int(_num(cf.get_value("video", "graphics", graphics), graphics)), 0, Quality.CINEMATIC)
	render_scale = clampf(_num(cf.get_value("video", "render_scale", render_scale), render_scale), 0.5, 1.0)
	perf_off = String(cf.get_value("debug", "perf_off", "")).split(",", false)
	debug_team_size = clampi(int(cf.get_value("debug", "team_size", 0)), 0, 50)
	auto_graphics = cf.get_value("video", "auto_graphics", auto_graphics) == true
	max_fps = int(_num(cf.get_value("video", "max_fps", max_fps), max_fps))
	if not max_fps in FPS_CHOICES:
		max_fps = 0
	shadows = cf.get_value("video", "shadows", shadows) == true
	screen_shake = cf.get_value("video", "screen_shake", screen_shake) == true
	master_volume = clampf(_num(cf.get_value("audio", "master_volume", master_volume), master_volume), 0.0, 1.0)
	sfx_volume = clampf(_num(cf.get_value("audio", "sfx_volume", sfx_volume), sfx_volume), 0.0, 1.0)
	ambience_volume = clampf(_num(cf.get_value("audio", "ambience_volume", ambience_volume), ambience_volume), 0.0, 1.0)
	music_volume = clampf(_num(cf.get_value("audio", "music_volume", music_volume), music_volume), 0.0, 1.0)
	tutorial_done = cf.get_value("tutorial", "done", tutorial_done) == true
	touch_size = clampf(_num(cf.get_value("touch", "size", touch_size), touch_size), 0.7, 1.4)
	touch_opacity = clampf(_num(cf.get_value("touch", "opacity", touch_opacity), touch_opacity), 0.3, 1.0)
	touch_aim_sensitivity = clampf(_num(cf.get_value("touch", "aim_sensitivity", touch_aim_sensitivity), touch_aim_sensitivity), 0.2, 1.0)
	touch_left_fire = cf.get_value("touch", "left_fire", touch_left_fire) == true
	touch_real_icons = cf.get_value("touch", "real_icons", touch_real_icons) == true
	touch_look_sensitivity = clampf(_num(cf.get_value("touch", "look_sensitivity", touch_look_sensitivity), touch_look_sensitivity), 0.15, 1.5)
	touch_layout = _layout(cf.get_value("touch", "layout", {}))
	touch_turn_accel = clampf(_num(cf.get_value("touch", "turn_accel", touch_turn_accel), touch_turn_accel), 0.0, 1.0)
	touch_fire_mode = clampi(int(_num(cf.get_value("touch", "fire_mode", touch_fire_mode), touch_fire_mode)), 0, 2)
	touch_gyro = clampi(int(_num(cf.get_value("touch", "gyro", touch_gyro), touch_gyro)), 0, 2)
	lobby_mode = String(cf.get_value("lobby", "mode", lobby_mode))
	lobby_map = String(cf.get_value("lobby", "map", lobby_map))
	loadout_primary = int(_num(cf.get_value("lobby", "primary", loadout_primary), loadout_primary))
	story_done = String(cf.get_value("story", "done", story_done))
	lobby_story = String(cf.get_value("story", "chosen", lobby_story))
	touch_gyro_sensitivity = clampf(_num(cf.get_value("touch", "gyro_sensitivity", touch_gyro_sensitivity), touch_gyro_sensitivity), 0.3, 3.0)
	touch_fire_sensitivity = clampf(_num(cf.get_value("touch", "fire_sensitivity", touch_fire_sensitivity), touch_fire_sensitivity), 0.3, 1.5)


## On launch: Cinematic chosen but Forward+ not running means the device refused it and the
## engine fell back to gl_compatibility (or the override file was lost). Back to Ultra and no
## override, so later launches start straight in the renderer that works; the settings page says
## why. Without an override the setting keeps Cinematic off: the effects need the renderer.
func _check_renderer() -> void:
	if graphics < Quality.CINEMATIC:
		if FileAccess.file_exists(Quality.RENDERER_OVERRIDE):
			Quality.write_renderer_override(graphics)
		return
	if Quality.forward_plus():
		return
	if FileAccess.file_exists(Quality.RENDERER_OVERRIDE) or not Quality.cinematic_available():
		renderer_fell_back = true
		graphics = Quality.ULTRA
		Quality.write_renderer_override(graphics)
		save_settings()
		print("[settings] Forward+ could not start on this device: graphics back to Ultra")
	else:
		renderer_restart = Quality.write_renderer_override(graphics)


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("general", "language", language)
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
	cf.set_value("video", "max_fps", max_fps)
	cf.set_value("video", "shadows", shadows)
	cf.set_value("video", "screen_shake", screen_shake)
	cf.set_value("audio", "master_volume", master_volume)
	cf.set_value("audio", "sfx_volume", sfx_volume)
	cf.set_value("audio", "ambience_volume", ambience_volume)
	cf.set_value("audio", "music_volume", music_volume)
	cf.set_value("tutorial", "done", tutorial_done)
	cf.set_value("touch", "size", touch_size)
	cf.set_value("touch", "opacity", touch_opacity)
	cf.set_value("touch", "aim_sensitivity", touch_aim_sensitivity)
	cf.set_value("touch", "left_fire", touch_left_fire)
	cf.set_value("touch", "real_icons", touch_real_icons)
	cf.set_value("touch", "look_sensitivity", touch_look_sensitivity)
	cf.set_value("touch", "layout", touch_layout)
	cf.set_value("touch", "turn_accel", touch_turn_accel)
	cf.set_value("touch", "fire_mode", touch_fire_mode)
	cf.set_value("touch", "gyro", touch_gyro)
	cf.set_value("lobby", "mode", lobby_mode)
	cf.set_value("lobby", "map", lobby_map)
	cf.set_value("lobby", "primary", loadout_primary)
	if not story_done.is_empty():
		cf.set_value("story", "done", story_done)
	if not lobby_story.is_empty():
		cf.set_value("story", "chosen", lobby_story)
	cf.set_value("touch", "gyro_sensitivity", touch_gyro_sensitivity)
	cf.set_value("touch", "fire_sensitivity", touch_fire_sensitivity)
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
		"mouse_sensitivity":
			mouse_sensitivity = clampf(float(value), 0.05, 1.0)
		"fov":
			fov = clampf(float(value), FOV_MIN, FOV_MAX)
		"invert_y":
			invert_y = bool(value)
		"graphics":
			graphics = clampi(int(value), 0, Quality.CINEMATIC if Quality.cinematic_available() else Quality.ULTRA)
			auto_graphics = false
			renderer_restart = Quality.write_renderer_override(graphics)
		"auto_graphics":
			auto_graphics = bool(value)
		"max_fps":
			max_fps = int(value) if int(value) in FPS_CHOICES else 0
		"shadows":
			shadows = bool(value)
		"screen_shake":
			screen_shake = bool(value)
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
		"tutorial_done":
			tutorial_done = bool(value)
		"touch_size":
			touch_size = clampf(float(value), 0.7, 1.4)
		"touch_opacity":
			touch_opacity = clampf(float(value), 0.3, 1.0)
		"touch_aim_sensitivity":
			touch_aim_sensitivity = clampf(float(value), 0.2, 1.0)
		"touch_left_fire":
			touch_left_fire = bool(value)
		"touch_real_icons":
			touch_real_icons = bool(value)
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
		"loadout_primary":
			loadout_primary = int(value)
		"story_done":
			story_done = String(value)
		"lobby_story":
			lobby_story = String(value)
		"touch_gyro":
			touch_gyro = clampi(int(value), 0, 2)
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
