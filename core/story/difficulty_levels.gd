class_name DifficultyLevels
extends RefCounted
## The difficulty levels of the story (Easy, Normal, Hard, Veteran), read from data/difficulty.json.
## Each level is a set of multipliers; Normal is all 1.0, so it reproduces the numbers the missions
## were written with. The server validates the level a client asks for against this table (an
## unknown one is Normal) and applies it; nothing here is chosen by a client but the level's id.
##
## Multipliers (all > 0):
##   enemies  enemies sent per step (clear, rescue guards, search guards; never fewer than one where
##            the mission sends any) and the most alive at once in a hold
##   wave     the size of a hold's wave
##   skill    the mercenaries' aim and reaction (BotBrain.skill: its spread is divided by it, its
##            reaction time too)
##   damage   what a mercenary's hit does to the player
##   time     the seconds a hold or a plant takes
##   xp       the reward (see StoryMission.reward_xp)
## `tier_skill`: each campaign tier (a mission's `tier`) adds this share to the mercenaries' aim.

const DATA := "res://data/difficulty.json"
## A hold's wave at Normal (enemies every HOLD_EVERY seconds) and the most alive at once; the level
## scales them (`wave` the first, `enemies` the second).
const HOLD_WAVE := 2
const HOLD_MAX := 4
const KEYS := ["enemies", "wave", "skill", "damage", "time", "xp"]

static var _table: Dictionary = {}


## The table: {"default": id, "tier_skill": float, "levels": {id: {name, <KEYS>}}, "order": [ids]}.
static func table() -> Dictionary:
	if _table.is_empty():
		_table = parse(_read())
	return _table


static func _read() -> Variant:
	var f := FileAccess.open(DATA, FileAccess.READ)
	return JSON.parse_string(f.get_as_text()) if f else null


## A table from the JSON's parsed data (an empty or broken one gives just Normal).
static func parse(d: Variant) -> Dictionary:
	var out := {"default": "normal", "tier_skill": 0.0, "levels": {}, "order": []}
	if d is Dictionary:
		out["default"] = String((d as Dictionary).get("default", "normal"))
		var ts: Variant = (d as Dictionary).get("tier_skill", 0.0)
		out["tier_skill"] = clampf(float(ts), 0.0, 0.2) if (ts is float or ts is int) else 0.0
		var lv: Variant = (d as Dictionary).get("levels", [])
		if lv is Array:
			for l: Variant in lv:
				if not l is Dictionary or String((l as Dictionary).get("id", "")).is_empty():
					continue
				var e := {"name": String((l as Dictionary).get("name", ""))}
				for k: String in KEYS:
					var v: Variant = (l as Dictionary).get(k, 1.0)
					e[k] = clampf(float(v), 0.05, 10.0) if (v is float or v is int) and is_finite(float(v)) else 1.0
				(out["levels"] as Dictionary)[String((l as Dictionary)["id"])] = e
				(out["order"] as Array).append(String((l as Dictionary)["id"]))
	if not (out["levels"] as Dictionary).has("normal"):
		var n := {"name": "difficulty.normal"}
		for k: String in KEYS:
			n[k] = 1.0
		(out["levels"] as Dictionary)["normal"] = n
		(out["order"] as Array).append("normal")
	if not (out["levels"] as Dictionary).has(String(out["default"])):
		out["default"] = "normal"
	return out


## Problems with a table (an empty list when sound): Normal is all 1.0, and every multiplier rises
## (or stays) from Easy to Normal to Hard to Veteran, in the order of the file; `damage`, `skill`,
## `enemies`, `wave`, `time` and `xp` alike.
static func problems(t: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var levels: Dictionary = t["levels"]
	var order: Array = t["order"]
	if not levels.has("normal"):
		out.append("no normal level")
		return out
	for k: String in KEYS:
		if not is_equal_approx(float(levels["normal"][k]), 1.0):
			out.append("normal.%s is not 1.0" % k)
		var prev := -INF
		for id: String in order:
			var v := float(levels[id][k])
			if v < prev:
				out.append("%s.%s (%.2f) is below the level before it" % [id, k, v])
			prev = v
	return out


## Ids in order, easiest first.
static func ids() -> Array:
	return (table()["order"] as Array).duplicate()


## `id` if it is a known level, else the default (Normal): the one gate every level goes through.
static func normalize(id: Variant) -> String:
	if id is String and (id as String).length() <= 24 and (table()["levels"] as Dictionary).has(id):
		return id as String
	return String(table()["default"])


## One multiplier of a level (an unknown level is Normal; an unknown key 1.0).
static func mult(id: Variant, key: String) -> float:
	var e: Dictionary = (table()["levels"] as Dictionary)[normalize(id)]
	return float(e.get(key, 1.0))


## The text key of a level's name.
static func name_key(id: Variant) -> String:
	return String((table()["levels"] as Dictionary)[normalize(id)].get("name", ""))


## The level after `id` in the order, round to the first (the lobby's button).
static func next_id(id: Variant) -> String:
	var order: Array = table()["order"]
	return String(order[(order.find(normalize(id)) + 1) % order.size()])


## The share a campaign tier adds to the mercenaries' aim, per tier.
static func tier_skill() -> float:
	return float(table()["tier_skill"])


## The size of a hold's wave, and the most of its enemies alive at once, at level `id`.
static func hold_wave(id: Variant) -> int:
	return scaled(HOLD_WAVE, mult(id, "wave"))


static func hold_max(id: Variant) -> int:
	return scaled(HOLD_MAX, mult(id, "enemies"))


## `n` things the mission sends, scaled by `m`: none stays none, else at least one.
static func scaled(n: int, m: float) -> int:
	return 0 if n <= 0 else maxi(1, roundi(float(n) * m))
