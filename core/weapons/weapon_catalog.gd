class_name WeaponCatalog
extends RefCounted
## The owner's list of 100 weapons (data/weapons/catalog.json, made from his spreadsheet by
## tools/weapons/import_catalog.py): each with its name, category, damage, range, rounds a minute,
## magazine, reload, handling (of 100), the level that opens it and the model it is drawn with.
## The firearms with a model we have become WeaponData: the category's built-in weapon is the
## template (how it kicks, spreads, aims, sounds), and the list's numbers are put on it. The rest
## (light machine guns, launchers, melee, throwables) wait for their models and their own rules.

const PATH := "res://data/weapons/catalog.json"
## A category's template, among the built-in weapons (data/weapons/).
const TEMPLATE := {
	"assault_rifle": "res://data/weapons/rifle.tres", "smg": "res://data/weapons/rifle.tres",
	"dmr": "res://data/weapons/dmr.tres", "sniper": "res://data/weapons/dmr.tres",
	"shotgun": "res://data/weapons/shotgun.tres", "pistol": "res://data/weapons/pistol.tres",
	"lmg": "res://data/weapons/rifle.tres",
}
## A category's model when the list gives none (the light machine guns: the owner's chosen model).
const CATEGORY_MODEL := {"lmg": "LMG"}
## Models the game can draw in the hands and on the ground.
const MODELS := ["AK47", "MP5", "M14", "M700", "1911", "Mac10", "Tec9", "carbine", "Shotgun", "LMG"]
## Handling the templates are tuned for: a weapon handling better aims and steadies faster.
const HANDLING := 70.0

static var _entries: Array = []


## Every row of the list, as read (Dictionaries: id, ar, en, category, damage, range, rpm,
## magazine, reload, handling, dps, level, model, like, pack).
static func entries() -> Array:
	if _entries.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_entries = (d as Dictionary).get("weapons", [])
	return _entries


## The rows that are firearms of a template category with a model we have, in the list's order.
static func playable() -> Array:
	return entries().filter(func(e: Dictionary) -> bool:
		return TEMPLATE.has(String(e["category"])) and model_of(e) in MODELS)


## Row `e`'s model: its own, else its category's.
static func model_of(e: Dictionary) -> String:
	var m := String(e.get("model", ""))
	return m if m != "" else String(CATEGORY_MODEL.get(String(e["category"]), ""))


## Row `e` as a weapon: its category's template with the list's numbers.
static func make_data(e: Dictionary) -> WeaponData:
	var cat := String(e["category"])
	var t: WeaponData = (load(TEMPLATE[cat]) as WeaponData).duplicate()
	var range_m := float(e["range"])
	# The template's recording (its sound falls back to its id, which the row's id replaces: a
	# catalog rifle or pistol fired without a sound before 2026-10-29).
	t.sound = t.sound_kind()
	t.id = String(e["id"])
	t.name_key = "weapon." + t.id
	t.category = cat
	# (Its bullet flies as its template's, the DMR's; a sniper's faster.)
	if cat == "sniper":
		t.bullet_speed = 900.0
	t.unlock_level = int(e["level"])
	t.model = model_of(e)
	t.icon = {"assault_rifle": "rifle", "smg": "rifle", "dmr": "dmr", "sniper": "dmr", "shotgun": "shotgun", "pistol": "pistol", "lmg": "rifle"}[cat]
	t.damage = float(e["damage"])
	t.rounds_per_minute = float(e["rpm"])
	t.magazine = int(e["magazine"])
	t.reserve = t.magazine * (5 if cat in ["sniper", "shotgun"] else 4)
	t.reload_time = float(e["reload"])
	t.reload_empty_time = float(e["reload"]) * 1.2
	# Its range, with the template's falloff in the same proportion.
	var k := range_m / maxf(t.max_range, 1.0)
	t.max_range = range_m
	t.falloff_start *= k
	t.falloff_end *= k
	var h := HANDLING / clampf(float(e["handling"]), 20.0, 100.0)
	t.spread_hip *= h
	t.ads_time *= h
	t.equip_time *= h
	# A machine pistol fires on its own.
	if cat == "pistol" and String(e.get("like", "")).contains("آلي"):
		t.automatic = true
	if cat == "smg":
		t.sound = "smg"
	if cat == "sniper":
		t.sound = "sniper"
		t.automatic = false
		t.ads_fov_factor = 0.22
	return t


## The playable rows as weapons.
static func weapons() -> Array[WeaponData]:
	var out: Array[WeaponData] = []
	for e: Dictionary in playable():
		out.append(make_data(e))
	return out
