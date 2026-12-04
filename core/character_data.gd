class_name CharacterData
extends RefCounted
## Persistent state of one player character. Pure data and rules with no scene-tree access,
## so the same class can later run on an authoritative server.

const SCHEMA_VERSION := 4
const ATTRIBUTE_KEYS: Array[String] = ["strength", "endurance", "agility", "reflexes", "stamina", "tactical"]
const SKILL_KEYS: Array[String] = ["melee", "marksmanship", "tactics", "fitness"]
## Combat proficiency is the weighted mean of the combat skills. It measures how trained the
## character is; it is not a probability of winning a fight.
const PROFICIENCY_WEIGHTS := {"melee": 0.35, "marksmanship": 0.4, "tactics": 0.25}
## Number of options per appearance field (values are indices 0..n-1).
const APPEARANCE_LIMITS := {"body_type": 3, "skin_tone": 6, "hair_style": 5, "hair_color": 6, "outfit_color": 6}
const STARTER_ITEMS: Array[String] = ["item.clothes_basic", "item.hand_wraps", "item.water_flask"]
const STAT_KEYS: Array[String] = ["distance_walked", "distance_sprinted", "jumps", "training_hits", "play_seconds", "meals", "nights_slept", "kills", "matches"]
const STARTER_SUPPLIES := {"item.dates": 3, "item.bread": 1}

var id: String = ""
var display_name: String = ""
var created_unix: int = 0
## In-game day on which the character was born (negative: before the journey started).
var birth_day: int = 0
var last_birthday_age: int = 18
var appearance: Dictionary = {}
var attributes: Dictionary = {}
var skills: Dictionary = {}
var xp: float = 0.0
var level: int = 1
## Attribute points earned by levelling and not yet spent.
var free_points: int = 0
var health: float = 100.0
var fatigue: float = 0.0
## 100 = satisfied, 0 = starving / dehydrated.
var hunger: float = 100.0
var thirst: float = 100.0
## Consumables by item id -> count (definitions in ItemCatalog).
var supplies: Dictionary = {}
var flask_ml: float = 0.0
## Activity -> {"day": int, "amount": float}; drives the daily soft limit on training.
var practice: Dictionary = {}
var stats: Dictionary = {}
var inventory: Array = []
var history: Array = []
var achievements: Array = []
## The heirloom (Lineage): the in-game day he retired (-1: serving), and the record he left.
var retired_day: int = -1
var retired_heirloom: Dictionary = {}
## Heirlooms handed down to him (his teacher's, and those his teacher had), newest last, and his
## line: the warriors before him, [{"name", "years", "kills"}], his teacher last.
var heirlooms: Array = []
var lineage: Array = []
## The payments already taken (their transaction ids, the newest last, at most MAX_TXNS): a
## payment told twice (a resent message, a reconnect) is taken once.
var txns: Array = []
const MAX_TXNS := 200
## Story missions in progress: mission id -> its checkpoint (StoryCheckpoint, signed by the server
## that ran it), so a quit does not lose the progress.
var story_checkpoints: Dictionary = {}


static func default_appearance() -> Dictionary:
	return {"body_type": 1, "skin_tone": 2, "hair_style": 1, "hair_color": 0, "outfit_color": 0}


## A valid creation spread: the base everywhere, with the creation points dealt out in order.
static func default_attributes(cfg: BalanceConfig) -> Dictionary:
	var out := {}
	for i in ATTRIBUTE_KEYS.size():
		var share := cfg.creation_points / ATTRIBUTE_KEYS.size() + (1 if i < cfg.creation_points % ATTRIBUTE_KEYS.size() else 0)
		out[ATTRIBUTE_KEYS[i]] = cfg.attribute_base + share
	return out


## Builds a brand-new character, or returns null when the inputs break creation rules.
static func create(name: String, look: Dictionary, attrs: Dictionary, cfg: BalanceConfig, start_day: int) -> CharacterData:
	if NameRules.validate(name) != "" or not is_valid_appearance(look) or AttributeRules.validate(attrs, cfg) != "":
		return null
	var ch := CharacterData.new()
	ch.id = _random_id()
	ch.display_name = NameRules.normalize(name)
	ch.created_unix = int(Time.get_unix_time_from_system())
	ch.birth_day = start_day - cfg.start_age * cfg.days_per_year
	ch.last_birthday_age = cfg.start_age
	ch.appearance = look.duplicate()
	for key in ATTRIBUTE_KEYS:
		ch.attributes[key] = float(attrs[key])
	for key in SKILL_KEYS:
		ch.skills[key] = cfg.skill_start
	ch.health = Vitals.max_health(ch, cfg)
	for key in STAT_KEYS:
		ch.stats[key] = 0.0
	ch.inventory = STARTER_ITEMS.duplicate()
	ch.supplies = STARTER_SUPPLIES.duplicate()
	ch.flask_ml = cfg.flask_capacity_ml
	ch.history.append({"day": start_day, "event": "history.created"})
	return ch


static func is_valid_appearance(look: Dictionary) -> bool:
	if look.size() != APPEARANCE_LIMITS.size():
		return false
	for key in APPEARANCE_LIMITS:
		if not look.has(key) or not (look[key] is int or look[key] is float):
			return false
		var v := int(look[key])
		if v != look[key] or v < 0 or v >= int(APPEARANCE_LIMITS[key]):
			return false
	return true


func combat_proficiency() -> float:
	var total := 0.0
	for key in PROFICIENCY_WEIGHTS:
		total += float(skills.get(key, 0.0)) * float(PROFICIENCY_WEIGHTS[key])
	return total


func age_on_day(day: int, cfg: BalanceConfig) -> int:
	return floori(float(day - birth_day) / float(cfg.days_per_year))


func add_history(day: int, event: String, args: Dictionary = {}) -> void:
	history.append({"day": day, "event": event, "args": args})
	if history.size() > 200:
		history.pop_front()


func to_dict() -> Dictionary:
	return {
		"id": id, "name": display_name, "created_unix": created_unix,
		"birth_day": birth_day, "last_birthday_age": last_birthday_age,
		"appearance": appearance.duplicate(), "attributes": attributes.duplicate(),
		"skills": skills.duplicate(), "xp": xp, "level": level, "free_points": free_points,
		"health": health, "fatigue": fatigue, "practice": practice.duplicate(true),
		"hunger": hunger, "thirst": thirst, "supplies": supplies.duplicate(), "flask_ml": flask_ml,
		"stats": stats.duplicate(), "inventory": inventory.duplicate(),
		"history": history.duplicate(true), "achievements": achievements.duplicate(),
		"retired_day": retired_day, "retired_heirloom": retired_heirloom.duplicate(true),
		"heirlooms": heirlooms.duplicate(true), "lineage": lineage.duplicate(true),
		"txns": txns.duplicate(), "story_checkpoints": story_checkpoints.duplicate(true),
	}


## Rebuilds a character from saved data. Returns null if required fields are missing or the
## wrong type; out-of-range numbers are clamped so a hand-edited save cannot exceed the caps.
static func from_dict(d: Dictionary, cfg: BalanceConfig) -> CharacterData:
	for key in ["id", "name", "birth_day", "appearance", "attributes", "skills", "level"]:
		if not d.has(key):
			return null
	if not (d["id"] is String and d["name"] is String and d["appearance"] is Dictionary
			and d["attributes"] is Dictionary and d["skills"] is Dictionary):
		return null
	if NameRules.validate(d["name"]) != "" or not is_valid_appearance(d["appearance"]):
		return null
	var ch := CharacterData.new()
	ch.id = d["id"]
	ch.display_name = d["name"]
	ch.created_unix = int(d.get("created_unix", 0))
	ch.birth_day = int(d["birth_day"])
	ch.last_birthday_age = int(d.get("last_birthday_age", cfg.start_age))
	for key in APPEARANCE_LIMITS:
		ch.appearance[key] = int(d["appearance"][key])
	for key in ATTRIBUTE_KEYS:
		if not _is_number(d["attributes"].get(key)):
			return null
		ch.attributes[key] = clampf(float(d["attributes"][key]), cfg.attribute_floor, cfg.attribute_cap)
	for key in SKILL_KEYS:
		if not _is_number(d["skills"].get(key)):
			return null
		ch.skills[key] = clampf(float(d["skills"][key]), 0.0, cfg.skill_cap)
	ch.level = clampi(int(d["level"]), 1, cfg.max_level)
	ch.xp = maxf(0.0, _num_or(d.get("xp"), 0.0))
	ch.free_points = clampi(int(_num_or(d.get("free_points"), 0.0)), 0, cfg.max_level * cfg.attribute_points_per_level)
	ch.health = clampf(_num_or(d.get("health"), Vitals.max_health(ch, cfg)), 1.0, Vitals.max_health(ch, cfg))
	ch.fatigue = clampf(float(d.get("fatigue", 0.0)), 0.0, 100.0)
	ch.hunger = clampf(_num_or(d.get("hunger"), 100.0), 0.0, 100.0)
	ch.thirst = clampf(_num_or(d.get("thirst"), 100.0), 0.0, 100.0)
	ch.flask_ml = clampf(_num_or(d.get("flask_ml"), cfg.flask_capacity_ml), 0.0, cfg.flask_capacity_ml)
	var sup: Variant = d.get("supplies", {})
	if sup is Dictionary:
		for k in sup:
			if k is String and _is_number(sup[k]) and int(sup[k]) > 0:
				ch.supplies[k] = mini(int(sup[k]), 999)
	var p: Variant = d.get("practice", {})
	ch.practice = p.duplicate(true) if p is Dictionary else {}
	var s: Variant = d.get("stats", {})
	for key in STAT_KEYS:
		ch.stats[key] = maxf(0.0, float(s.get(key, 0.0))) if s is Dictionary and _is_number(s.get(key, 0.0)) else 0.0
	for field in ["inventory", "history", "achievements"]:
		var arr: Variant = d.get(field, [])
		if arr is Array:
			ch.set(field, arr.duplicate(true))
	ch.retired_day = maxi(-1, int(_num_or(d.get("retired_day"), -1.0)))
	var rh: Variant = d.get("retired_heirloom", {})
	ch.retired_heirloom = Lineage.clean_heirloom(rh, cfg) if rh is Dictionary and not (rh as Dictionary).is_empty() else {}
	if ch.retired_day < 0:
		ch.retired_heirloom = {}
	var hl: Variant = d.get("heirlooms", [])
	if hl is Array:
		for h: Variant in hl:
			var c := Lineage.clean_heirloom(h, cfg) if h is Dictionary else {}
			if not c.is_empty() and not ch.heirlooms.any(func(o: Dictionary) -> bool: return o["id"] == c["id"]):
				ch.heirlooms.append(c)
		ch.heirlooms = ch.heirlooms.slice(-Lineage.MAX_HEIRLOOMS)
	var ln: Variant = d.get("lineage", [])
	if ln is Array:
		for a: Variant in ln:
			var c := Lineage.clean_ancestor(a) if a is Dictionary else {}
			if not c.is_empty():
				ch.lineage.append(c)
		ch.lineage = ch.lineage.slice(-Lineage.MAX_ANCESTORS)
	var tx: Variant = d.get("txns", [])
	if tx is Array:
		for t: Variant in tx:
			if t is String and (t as String).length() <= 80 and not ch.txns.has(t):
				ch.txns.append(t)
		ch.txns = ch.txns.slice(-MAX_TXNS)
	var scp: Variant = d.get("story_checkpoints", {})
	if scp is Dictionary:
		for mid: Variant in scp:
			var c := StoryCheckpoint.clean(scp[mid])
			if mid is String and not c.is_empty() and String(mid) == String(c["m"]) and ch.story_checkpoints.size() < 16:
				ch.story_checkpoints[mid] = c
	return ch


## Takes a payment of `xp` once: false when `txn` was already taken (nothing added).
func take_payment(txn: String, xp: float, cfg: BalanceConfig) -> bool:
	if txn == "" or txns.has(txn):
		return false
	txns.append(txn)
	if txns.size() > MAX_TXNS:
		txns.pop_front()
	Progression.add_xp(self, maxf(xp, 0.0), cfg)
	return true


## Takes a match's experience once (its transaction id, see TdmMatch.match_txn): the levels gained,
## or -1 when `txn` was already taken (nothing added), as with take_payment.
func take_match_xp(txn: String, xp: float, cfg: BalanceConfig) -> int:
	if txn == "" or txns.has(txn):
		return -1
	txns.append(txn)
	if txns.size() > MAX_TXNS:
		txns.pop_front()
	return Progression.add_xp(self, maxf(xp, 0.0), cfg)


static func _num_or(v: Variant, fallback: float) -> float:
	return float(v) if _is_number(v) else fallback


static func _is_number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v))


static func _random_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var parts := PackedStringArray()
	for i in 4:
		parts.append("%08x" % rng.randi())
	return "".join(parts)
