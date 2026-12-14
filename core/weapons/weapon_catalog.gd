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
## A model's own recording where its family sounds unlike its category's template (the gun in the
## hands should sound like the one drawn): the AK-pattern rifles a 7.62x39 rifle, the machine pistols
## a fast 7.62x25 sub-machine gun, the big-bore pistol a .45, the light machine gun the heavier
## 7.62 played lower, the 7.62x51 rifles (marksman and battle rifles on the long-action model) a
## full-power 7.62x54 bolt rifle (sniper rifles keep the sniper's). The recordings:
## tools/audio/import_firearm_sounds.py.
const MODEL_SOUND := {"AK47": "ak", "Mac10": "mp", "Tec9": "mp", "1911": "pistol45", "LMG": "lmg", "M14": "battle"}
## A pistol row's recording by what the owner's list says it is like (its "like" words): a 9 mm
## the 9 mm pistol, a revolver the .38 revolver, a heavy one the .45 played lower; any other the
## model's.
const PISTOL_LIKE := [["9مم", "pistol", 1.0], ["ريفولفر", "revolver", 1.0], ["ثقيل", "pistol45", 0.9]]

static var _entries: Array = []
static var _piercing := {}
const PIERCING_PATH := "res://data/weapons/armour_piercing.json"


## Armour piercing by category (data/weapons/armour_piercing.json).
static func piercing() -> Dictionary:
	if _piercing.is_empty():
		var f := FileAccess.open(PIERCING_PATH, FileAccess.READ)
		var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
		_piercing = d if d is Dictionary else {"about": ""}
	return _piercing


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
	t.armor_piercing = float(piercing().get(cat, t.armor_piercing))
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
	else:
		sound_of(e, t)
	set_modes(e, t)
	set_pattern(e, t)
	t.reload_pitch = float((handling_sounds().get("reload_pitch", {}) as Dictionary).get(cat, t.reload_pitch))
	return t


static var _handling := {}
const HANDLING_SOUNDS_PATH := "res://data/weapons/handling_sounds.json"


## data/weapons/handling_sounds.json: reload sounds by kind, and how far another's reload is heard.
static func handling_sounds() -> Dictionary:
	if _handling.is_empty():
		var f := FileAccess.open(HANDLING_SOUNDS_PATH, FileAccess.READ)
		var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
		_handling = d if d is Dictionary else {"about": ""}
	return _handling


## Row `e`'s recoil pattern (data/weapons/recoil_patterns.json): its kind's, then whatever the
## entry under "like" for the first word its description holds overrides.
static func set_pattern(e: Dictionary, t: WeaponData) -> void:
	var cfg := recoil_patterns()
	var p: Dictionary = (cfg.get(String(e["category"]), {}) as Dictionary).duplicate()
	var like := String(e.get("like", ""))
	var by_like: Dictionary = cfg.get("like", {})
	for word: String in by_like:
		if like.contains(word):
			p.merge(by_like[word], true)
			break
	t.pattern_straight = int(p.get("straight", t.pattern_straight))
	t.pattern_width = float(p.get("width", t.pattern_width))
	t.pattern_pace = float(p.get("pace", t.pattern_pace))
	t.pattern_jitter = float(p.get("jitter", t.pattern_jitter))
	t.pattern_climb = float(p.get("climb", t.pattern_climb))


static var _patterns := {}
const PATTERNS_PATH := "res://data/weapons/recoil_patterns.json"


static func recoil_patterns() -> Dictionary:
	if _patterns.is_empty():
		var f := FileAccess.open(PATTERNS_PATH, FileAccess.READ)
		var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
		_patterns = d if d is Dictionary else {"about": ""}
	return _patterns


## Row `e`'s fire modes (data/weapons/fire_modes.json, by kind) on `t`; `automatic` follows the one
## it starts in.
static func set_modes(e: Dictionary, t: WeaponData) -> void:
	var cfg := fire_modes()
	var kind := String(e["category"])
	if kind == "pistol" and t.automatic:
		kind = "machine_pistol"
	elif kind == "assault_rifle" and String(e.get("like", "")).contains("رشقات"):
		kind = "burst_rifle"
	if not cfg.has(kind):
		return
	t.fire_modes = PackedStringArray(cfg[kind])
	t.automatic = t.fire_modes[0] == "auto"
	t.burst_rounds = int(cfg.get("burst_rounds", t.burst_rounds))
	t.burst_rpm = t.rounds_per_minute * float(cfg.get("burst_rpm_factor", 1.0))


static var _modes := {}
const MODES_PATH := "res://data/weapons/fire_modes.json"


static func fire_modes() -> Dictionary:
	if _modes.is_empty():
		var f := FileAccess.open(MODES_PATH, FileAccess.READ)
		var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
		_modes = d if d is Dictionary else {"about": ""}
	return _modes


## Puts row `e`'s own recording (and pitch) on `t` where its model or its "like" words call for one.
static func sound_of(e: Dictionary, t: WeaponData) -> void:
	if String(e["category"]) == "pistol" and not t.automatic:
		var like := String(e.get("like", ""))
		for rule: Array in PISTOL_LIKE:
			if like.contains(String(rule[0])):
				t.sound = String(rule[1])
				t.sound_pitch = float(rule[2])
				return
	if MODEL_SOUND.has(t.model):
		t.sound = String(MODEL_SOUND[t.model])


## The playable rows as weapons.
static func weapons() -> Array[WeaponData]:
	var out: Array[WeaponData] = []
	for e: Dictionary in playable():
		out.append(make_data(e))
	return out
