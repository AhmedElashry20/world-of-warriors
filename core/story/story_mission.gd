class_name StoryMission
extends RefCounted
## A story mission (the owner: "the game should have stories"), read from data/story/<id>.json:
## a title, briefing lines, and steps done one after the other. Pure logic: the server runs it and
## sends clients `to_array()`; places are given as names the map resolves (`at`), and every text
## is a key in localization/strings.csv. Armies and people are fictional (no real nations).
##
## Step kinds:
##   "goto"    reach `at` (within `radius` m)
##   "clear"   no enemy left within `radius` m of `at` (after `count` were sent there)
##   "hold"    stay within `radius` m of `at` for `seconds` while enemies come (being away pauses it)
##   "plant"   at `at` (within `radius` m), hold USE for `seconds` (charges, a device); what is done
##             stays done if let go
##   "extract" reach `at` to end the mission (won)
## A step may carry `"escort": {"ally": <index in allies>, "lost": <text key>}`: if that ally falls
## while the step is in play, the mission is lost (the text says why).
## Each step may carry `lines`: [{"who": key, "say": key, "after": seconds}], radio lines shown in
## order once the step starts.

const DATA := "res://data/story/%s.json"
const KINDS := ["goto", "clear", "hold", "plant", "extract"]
enum State { BRIEFING, PLAYING, WON, FAILED }

var id := ""
var title_key := ""
var map_name := ""
## The light it is played under (a TimeOfDay preset).
var time_name := "noon"
var briefing: PackedStringArray = []
## The names over the friendly soldiers with the player (keys), in the order they join.
var allies: PackedStringArray = []
## True when the allies come with the player (Hana, Yasser: they meet the player and go with them);
## false, they hold the place (Rashid's section, pinned at Masmak's gate).
var allies_follow := false
## Experience for finishing it the first time (paid once, under reward_txn).
var xp := 0
var steps: Array[Dictionary] = []
## Where the run is: the step, its progress (seconds held), seconds since it began, state.
var index := 0
var held := 0.0
var step_time := 0.0
var state := State.BRIEFING
## Lines already said in this step (how many of its `lines`).
var said := 0
## Holding: seconds the place has been overrun (OVERRUN_ENEMIES or more enemies in it while the
## player is away from it); at OVERRUN_TIME the mission is lost. It recovers while it is not.
const OVERRUN_ENEMIES := 3
const OVERRUN_TIME := 12.0
var overrun := 0.0
## Why a lost mission was lost: a text key ("" for being overrun, or not lost).
var fail_key := ""


const ORDER := "res://data/story/order.json"


## The missions in the order they are played.
static func order() -> Array:
	var f := FileAccess.open(ORDER, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
	return d if d is Array else []


## The first mission not yet done (`done`: ids); the last one once all are.
static func next_id(done: PackedStringArray) -> String:
	var all := order()
	for id: Variant in all:
		if not String(id) in done:
			return String(id)
	return String(all.back()) if not all.is_empty() else ""


## The missions open to play: every one done, and the next after them (in order).
static func open_ids(done: PackedStringArray) -> Array:
	var out: Array = []
	for id: Variant in order():
		out.append(String(id))
		if not String(id) in done:
			break
	return out


## The mission after `mission_id` in the order, "" after the last (the campaign is complete).
static func next_after(mission_id: String) -> String:
	var all := order()
	var i := all.find(mission_id)
	return String(all[i + 1]) if i >= 0 and i + 1 < all.size() else ""


## What the end screen's first button does: {"play": mission id ("" for none), "key": its label key
## ("" for none), "head": the heading key}. Lost: try this one again. Won: the next mission, or, after
## the last, nothing to play (the campaign is complete; the second button goes back to the menu).
static func end_plan(mission_id: String, lost: bool, why := "") -> Dictionary:
	if lost:
		return {"play": mission_id, "key": "story.retry", "head": why if not why.is_empty() else "story.failed_overrun"}
	var next := next_after(mission_id)
	if next.is_empty():
		return {"play": "", "key": "", "head": "story.campaign_complete"}
	return {"play": next, "key": "story.next", "head": "story.won"}


static func load_mission(mission_id: String) -> StoryMission:
	var f := FileAccess.open(DATA % mission_id, FileAccess.READ)
	if f == null:
		return null
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not d is Dictionary:
		return null
	return from_dict(d)


static func from_dict(d: Dictionary) -> StoryMission:
	var m := StoryMission.new()
	m.id = String(d.get("id", ""))
	m.title_key = String(d.get("title", ""))
	m.map_name = String(d.get("map", ""))
	m.time_name = String(d.get("time", "noon"))
	for b: Variant in d.get("briefing", []):
		m.briefing.append(String(b))
	for a: Variant in d.get("allies", []):
		m.allies.append(String(a))
	m.allies_follow = bool(d.get("allies_follow", false))
	m.xp = maxi(int(d.get("xp", 0)), 0)
	for s: Variant in d.get("steps", []):
		if s is Dictionary and String((s as Dictionary).get("kind", "")) in KINDS:
			m.steps.append(s)
	return m


## Problems with the data (an empty list when it is sound).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if id.is_empty() or title_key.is_empty() or map_name.is_empty():
		out.append("id, title and map are needed")
	if steps.is_empty():
		out.append("no steps")
	elif String(steps.back().get("kind")) != "extract":
		out.append("the last step must be an extract")
	if xp <= 0:
		out.append("xp: a reward is needed")
	for i in steps.size():
		var s := steps[i]
		if String(s.get("at", "")).is_empty() or String(s.get("objective", "")).is_empty():
			out.append("step %d: needs at and objective" % i)
		if String(s["kind"]) in ["hold", "plant"] and float(s.get("seconds", 0.0)) <= 0.0:
			out.append("step %d: %s needs seconds" % [i, s["kind"]])
		if String(s["kind"]) == "clear" and int(s.get("count", 0)) <= 0:
			out.append("step %d: clear needs a count" % i)
		var esc: Variant = s.get("escort")
		if esc != null and not (esc is Dictionary and int((esc as Dictionary).get("ally", -1)) >= 0 and int((esc as Dictionary).get("ally", -1)) < allies.size() and not String((esc as Dictionary).get("lost", "")).is_empty()):
			out.append("step %d: escort needs an ally of the mission and a lost text" % i)
	return out


## The mercenaries' aim for a player of `level` (BotBrain.skill): a new character meets the easy
## 0.6 (the auto player fell about 20 times in the first mission at 1.0), and each level after the
## first sharpens them a little, up to MAX_SKILL. The server uses the level the player's own side
## told it at Start: it only sets how hard their own mission is.
const BASE_SKILL := 0.6
const MAX_SKILL := 0.85
const SKILL_PER_LEVEL := 0.015
static func enemy_skill(level: int) -> float:
	return clampf(BASE_SKILL + SKILL_PER_LEVEL * float(maxi(level, 1) - 1), BASE_SKILL, MAX_SKILL)


## The transaction id of a mission's reward: one per mission, so a repeated message, or playing it
## again, never pays twice (CharacterData.take_match_xp keeps the ids it has taken).
static func reward_txn(mission_id: String) -> String:
	return "story:%s" % mission_id


func step() -> Dictionary:
	return steps[index] if index < steps.size() else {}


func radius() -> float:
	return float(step().get("radius", 6.0))


## Briefing read: play starts at the first step.
## `at`: the step to start from (a verified checkpoint's; 0 from the beginning).
func begin(at := 0) -> void:
	if state == State.BRIEFING:
		state = State.PLAYING
		_enter(clampi(at, 0, maxi(steps.size() - 1, 0)))


func fail(why := "") -> void:
	if state == State.PLAYING:
		state = State.FAILED
		fail_key = why


## The ally the current step has to keep alive (index in `allies`), or -1.
func escort_ally() -> int:
	var e: Variant = step().get("escort")
	return int((e as Dictionary).get("ally", -1)) if e is Dictionary else -1


## One server tick. `dist`: the player's distance (m) to the step's place; `enemies_near`: enemies
## alive within the step's radius of it (and, for "clear", how many of its count are left in all).
## Returns what happened: {"done": the step finished, "lines": line dictionaries to show now}.
func tick(dt: float, dist: float, enemies_near: int, using := false, escort_down := false) -> Dictionary:
	var out := {"done": false, "lines": []}
	if state != State.PLAYING:
		return out
	# The ally to keep alive fell: lost, whatever else the step has done.
	if escort_down and escort_ally() >= 0:
		fail(String((step()["escort"] as Dictionary).get("lost", "")))
		return out
	step_time += dt
	var lines: Array = step().get("lines", [])
	while said < lines.size() and step_time >= float((lines[said] as Dictionary).get("after", 0.0)):
		(out["lines"] as Array).append(lines[said])
		said += 1
	var inside := dist <= radius()
	var finished := false
	match String(step()["kind"]):
		"goto":
			finished = inside
		"clear":
			finished = enemies_near == 0 and step_time > 0.5
		"hold":
			if inside:
				held += dt
			finished = held >= float(step()["seconds"])
			if not inside and enemies_near >= OVERRUN_ENEMIES:
				overrun += dt
			else:
				overrun = maxf(overrun - dt, 0.0)
			if overrun >= OVERRUN_TIME and not finished:
				state = State.FAILED
				return out
		"plant":
			if inside and using:
				held += dt
			finished = held >= float(step()["seconds"])
		"extract":
			finished = inside
	if finished:
		out["done"] = true
		if index + 1 >= steps.size():
			state = State.WON
		else:
			_enter(index + 1)
	return out


func _enter(i: int) -> void:
	index = i
	held = 0.0
	overrun = 0.0
	step_time = 0.0
	said = 0


## Seconds left to hold (a "hold" or "plant" step), else 0.
func hold_left() -> float:
	return maxf(float(step().get("seconds", 0.0)) - held, 0.0) if String(step().get("kind", "")) in ["hold", "plant"] else 0.0


## [state, step index, seconds held, seconds overrun, why lost]: what clients need to show it.
func to_array() -> Array:
	return [state, index, held, overrun, fail_key]


func set_from_array(a: Array) -> void:
	if a.size() < 3:
		return
	state = int(a[0]) as State
	if int(a[1]) != index:
		_enter(int(a[1]))
	held = float(a[2])
	overrun = float(a[3]) if a.size() > 3 else 0.0
	fail_key = String(a[4]) if a.size() > 4 and a[4] is String and (a[4] as String).length() <= 80 else ""
