class_name LivingRun
extends RefCounted
## A mission from a Living World conversation (docs/LIVING_WORLD.md), played step by step: the test
## bed's copy of the Unreal rules' Wow::Living::Run (unreal/Source/WorldOfWarriors/Rules/WowLiving.h),
## kept to the same behaviour by tests/unit/test_living_run.gd. A card is the backend's mission:
## {"id", "npc", "money", "xp", "spec": {"title", "brief", "steps": [{"kind", "from", "to", "place",
## "npc", "escort", "animal", "count", "line"}]}}. Pure data, no scene access (the world feeds it).

const KINDS := ["delivery", "escort", "hunt", "clear", "goto", "talk"]
const MAX_STEPS := 5
## In-game hours each step is given (the Unreal Balance's Living*Hours).
const HOURS := {"delivery": 6.0, "hunt": 8.0, "clear": 4.0, "escort": 8.0, "goto": 2.0, "talk": 2.0}

var card: Dictionary = {}
var index := 0
var picked := false
var count := 0
var until := -1.0


static func is_mission_id(id: Variant) -> bool:
	if not id is String or not (id as String).begins_with("living:") or (id as String).length() != 43:
		return false
	for ch in (id as String).substr(7):
		if not ch in "0123456789abcdef-":
			return false
	return true


static func valid_step(s: Variant) -> bool:
	if not s is Dictionary:
		return false
	var d: Dictionary = s
	var c := int(d.get("count", 0))
	match String(d.get("kind", "")):
		"delivery":
			return String(d.get("from", "")) != "" and String(d.get("to", "")) != "" and d.get("from") != d.get("to")
		"escort":
			return String(d.get("escort", "")) != ""
		"hunt":
			return String(d.get("animal", "")) != "" and c >= 1 and c <= 20
		"clear":
			return String(d.get("place", "")) != "" and c >= 1 and c <= 20
		"goto":
			return String(d.get("place", "")) != ""
		"talk":
			return String(d.get("npc", "")) != ""
	return false


## The steps of a card (an empty array when it has none in the right form).
static func steps_of(c: Dictionary) -> Array:
	var spec: Variant = c.get("spec", {})
	if not spec is Dictionary:
		return []
	var steps: Variant = (spec as Dictionary).get("steps", [])
	return steps if steps is Array else []


static func valid_card(c: Variant) -> bool:
	if not c is Dictionary:
		return false
	var d: Dictionary = c
	if not is_mission_id(d.get("id")) or String(d.get("npc", "")) == "" or float(d.get("money", -1)) < 0 or float(d.get("xp", -1)) < 0:
		return false
	var steps := steps_of(d)
	if steps.is_empty() or steps.size() > MAX_STEPS:
		return false
	var escorts := 0
	for s: Variant in steps:
		if not valid_step(s):
			return false
		escorts += 1 if String((s as Dictionary)["kind"]) == "escort" else 0
	return escorts <= 1


func active() -> bool:
	return not card.is_empty()


func steps() -> Array:
	return steps_of(card)


## The step being played ({} when none).
func now() -> Dictionary:
	var s := steps()
	return s[index] if active() and index >= 0 and index < s.size() else {}


## Where to head for: a place (delivery: from, then to; goto, clear), a person (talk), an escort.
func target() -> String:
	var s := now()
	match String(s.get("kind", "")):
		"delivery":
			return String(s["to"] if picked else s["from"])
		"goto", "clear":
			return String(s["place"])
		"talk":
			return String(s["npc"])
		"escort":
			return String(s["escort"])
	return ""


func _out(result: String, key: String) -> Dictionary:
	var s := now()
	return {"result": result, "key": key, "mission": String(card.get("id", "")), "got": count,
		"need": 1 if String(s.get("kind", "")) == "delivery" else int(s.get("count", 0)), "step": index, "steps": steps().size()}


func accept(c: Dictionary, now_hours: float) -> Dictionary:
	if active():
		return {"result": "busy", "key": "living.busy", "mission": String(card.get("id", ""))}
	if not valid_card(c) or is_nan(now_hours) or is_inf(now_hours):
		return {"result": "invalid", "key": "living.npc_confused", "mission": String(c.get("id", ""))}
	card = c.duplicate(true)
	index = 0
	picked = false
	count = 0
	var hours := 0.0
	for s: Dictionary in steps():
		hours += float(HOURS.get(String(s["kind"]), 0.0))
	until = now_hours + hours if hours > 0.0 else -1.0
	return _out("accepted", "living.accepted")


func _advance() -> Dictionary:
	if index + 1 >= steps().size():
		return _end("done", "living.done")
	index += 1
	picked = false
	count = 0
	return _out("step_done", "living.step")


func _end(result: String, key: String) -> Dictionary:
	var o := _out(result, key)
	card = {}
	index = 0
	picked = false
	count = 0
	until = -1.0
	return o


## At a place: a delivery's parcel taken at "from" or handed over at "to"; a goto step reached.
func arrive(place: String) -> Dictionary:
	var s := now()
	if not active() or place == "":
		return {}
	var kind := String(s.get("kind", ""))
	if kind == "goto" and place == String(s["place"]):
		return _advance()
	if kind != "delivery":
		return {}
	if not picked and place == String(s["from"]):
		picked = true
		return _out("picked", "living.picked")
	if picked and place == String(s["to"]):
		return _advance()
	return {}


func talked(npc: String) -> Dictionary:
	var s := now()
	if not active() or String(s.get("kind", "")) != "talk" or npc == "" or npc != String(s["npc"]):
		return {}
	return _advance()


func killed(animal: String) -> Dictionary:
	var s := now()
	if not active() or String(s.get("kind", "")) != "hunt" or animal != String(s["animal"]):
		return {}
	count += 1
	return _advance() if count >= int(s["count"]) else _out("progress", "living.progress")


func check(now_hours: float) -> Dictionary:
	if not active() or until < 0.0 or not (now_hours > until):
		return {}
	return _end("failed", "living.late")


func lose() -> Dictionary:
	if not active() or String(now().get("kind", "")) != "delivery" or not picked:
		return {}
	return _end("failed", "living.lost")


func abandon() -> Dictionary:
	return _end("failed", "living.abandoned") if active() else {}


func save() -> Dictionary:
	return {"card": card.duplicate(true), "index": index, "picked": picked, "count": count, "until": until} if active() else {}


func restore(d: Variant) -> void:
	card = {}
	index = 0
	picked = false
	count = 0
	until = -1.0
	if not d is Dictionary or not valid_card((d as Dictionary).get("card")):
		return
	var s := steps_of(d["card"])
	var i := int(d.get("index", 0))
	if i < 0 or i >= s.size():
		return
	card = (d["card"] as Dictionary).duplicate(true)
	index = i
	var cur: Dictionary = s[i]
	picked = String(cur["kind"]) == "delivery" and bool(d.get("picked", false))
	count = clampi(int(d.get("count", 0)), 0, int(cur.get("count", 0)))
	var u: Variant = d.get("until", -1.0)
	until = float(u) if (u is float or u is int) else -1.0
