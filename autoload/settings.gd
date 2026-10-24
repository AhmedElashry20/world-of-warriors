extends Node
## Player preferences, persisted to user://settings.cfg and validated on load.

signal changed

const PATH := "user://settings.cfg"
const LANGUAGES: Array[String] = ["ar", "en"]
const TRANSLATIONS: Array[String] = ["res://localization/strings.en.translation", "res://localization/strings.ar.translation"]

var language: String = "ar"
var mouse_sensitivity: float = 0.25
var stick_sensitivity: float = 2.6
var fov: float = 75.0
var invert_y: bool = false
## 0 = low, 1 = medium, 2 = high, 3 = ultra (see env/quality.gd). Medium is the default.
var graphics: int = 1
## Lower the graphics tier by itself when a match runs too slowly (see AutoQuality); choosing a
## tier by hand turns it off.
var auto_graphics: bool = true
## Share of the screen resolution the 3D view is drawn at (0.5..1), on top of the tier's own.
var render_scale: float = 1.0
var master_volume: float = 0.8
## Shares of the master volume for gunfire and effects, and for wind and crowd (AudioSetup buses).
var sfx_volume: float = 1.0
var ambience_volume: float = 0.8


func _ready() -> void:
	AudioSetup.ensure()
	_ensure_translations()
	load_settings()
	var forced := String(GameState.cli.get("lang", ""))
	if forced in LANGUAGES:
		language = forced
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
	fov = clampf(_num(cf.get_value("video", "fov", fov), fov), 60.0, 100.0)
	invert_y = cf.get_value("controls", "invert_y", invert_y) == true
	graphics = clampi(int(_num(cf.get_value("video", "graphics", graphics), graphics)), 0, 3)
	render_scale = clampf(_num(cf.get_value("video", "render_scale", render_scale), render_scale), 0.5, 1.0)
	auto_graphics = cf.get_value("video", "auto_graphics", auto_graphics) == true
	master_volume = clampf(_num(cf.get_value("audio", "master_volume", master_volume), master_volume), 0.0, 1.0)
	sfx_volume = clampf(_num(cf.get_value("audio", "sfx_volume", sfx_volume), sfx_volume), 0.0, 1.0)
	ambience_volume = clampf(_num(cf.get_value("audio", "ambience_volume", ambience_volume), ambience_volume), 0.0, 1.0)


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("general", "language", language)
	cf.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cf.set_value("controls", "invert_y", invert_y)
	cf.set_value("video", "fov", fov)
	cf.set_value("video", "graphics", graphics)
	cf.set_value("video", "render_scale", render_scale)
	cf.set_value("video", "auto_graphics", auto_graphics)
	cf.set_value("audio", "master_volume", master_volume)
	cf.set_value("audio", "sfx_volume", sfx_volume)
	cf.set_value("audio", "ambience_volume", ambience_volume)
	cf.save(PATH)


func apply() -> void:
	TranslationServer.set_locale(language)
	for pair: Array in [["Master", master_volume], [AudioSetup.SFX, sfx_volume], [AudioSetup.AMBIENCE, ambience_volume]]:
		var bus := AudioServer.get_bus_index(pair[0])
		if bus >= 0:
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(pair[1], 0.0001)))
	changed.emit()


func set_value(key: String, value: Variant) -> void:
	match key:
		"language":
			if value in LANGUAGES:
				language = value
		"mouse_sensitivity":
			mouse_sensitivity = clampf(float(value), 0.05, 1.0)
		"fov":
			fov = clampf(float(value), 60.0, 100.0)
		"invert_y":
			invert_y = bool(value)
		"graphics":
			graphics = clampi(int(value), 0, 3)
			auto_graphics = false
		"auto_graphics":
			auto_graphics = bool(value)
		"render_scale":
			render_scale = clampf(float(value), 0.5, 1.0)
		"master_volume":
			master_volume = clampf(float(value), 0.0, 1.0)
		"sfx_volume":
			sfx_volume = clampf(float(value), 0.0, 1.0)
		"ambience_volume":
			ambience_volume = clampf(float(value), 0.0, 1.0)
		_:
			push_warning("Unknown setting: %s" % key)
			return
	save_settings()
	apply()


func _num(v: Variant, fallback: float) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else fallback


## Project settings already list the translations; this covers runs where they were not loaded.
func _ensure_translations() -> void:
	if TranslationServer.get_loaded_locales().has("ar"):
		return
	for p in TRANSLATIONS:
		if ResourceLoader.exists(p):
			TranslationServer.add_translation(load(p))
